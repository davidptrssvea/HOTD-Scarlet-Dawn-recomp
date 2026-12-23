// Process-only WASAPI capture. This module has no endpoint capture or microphone path.
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <mmsystem.h>
#include <opus.h>
#include <new>
#include <cstring>

#define API extern "C" __declspec(dllexport)
static constexpr int frames=960, channels=2, block=frames*channels;
static WAVEFORMATEX format={WAVE_FORMAT_PCM,2,48000,192000,4,16,0};

struct Completion final : IActivateAudioInterfaceCompletionHandler, IAgileObject {
    LONG refs=1;
    HANDLE event=CreateEventW(nullptr,TRUE,FALSE,nullptr);
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id,void** out) override {
        if(!out)return E_POINTER;
        if(id==__uuidof(IUnknown)||id==__uuidof(IActivateAudioInterfaceCompletionHandler))
            *out=static_cast<IActivateAudioInterfaceCompletionHandler*>(this);
        else if(id==__uuidof(IAgileObject))*out=static_cast<IAgileObject*>(this);
        else {*out=nullptr;return E_NOINTERFACE;}
        AddRef();return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override {return InterlockedIncrement(&refs);}
    ULONG STDMETHODCALLTYPE Release() override {
        LONG n=InterlockedDecrement(&refs);
        if(!n){CloseHandle(event);delete this;}
        return n;
    }
    HRESULT STDMETHODCALLTYPE ActivateCompleted(IActivateAudioInterfaceAsyncOperation*) override {
        SetEvent(event);return S_OK;
    }
};

struct Source {
    IAudioClient* client=nullptr;
    IAudioCaptureClient* capture=nullptr;
    ~Source(){
        if(client)client->Stop();
        if(capture)capture->Release();
        if(client)client->Release();
        CoUninitialize();
    }
    HRESULT start(DWORD pid){
        // AUDIOCLIENT_ACTIVATION_PARAMS layout (older MinGW lacks the SDK declaration).
        struct { DWORD processLoopback,target,includeTree; } params={1,pid,0};
        PROPVARIANT arg={};
        arg.vt=VT_BLOB;
        arg.blob={sizeof(params),reinterpret_cast<BYTE*>(&params)};
        auto* done=new(std::nothrow) Completion;
        if(!done)return E_OUTOFMEMORY;
        IActivateAudioInterfaceAsyncOperation* op=nullptr;
        HRESULT hr=done->event ? ActivateAudioInterfaceAsync(L"VAD\\Process_Loopback",
            __uuidof(IAudioClient),&arg,done,&op) : E_FAIL;
        if(SUCCEEDED(hr)){
            if(WaitForSingleObject(done->event,4000)!=WAIT_OBJECT_0)hr=HRESULT_FROM_WIN32(ERROR_TIMEOUT);
            else {
                HRESULT activated=E_FAIL;
                IUnknown* obj=nullptr;
                hr=op->GetActivateResult(&activated,&obj);
                if(SUCCEEDED(hr))hr=activated;
                if(SUCCEEDED(hr))hr=obj ? obj->QueryInterface(IID_PPV_ARGS(&client)) : E_FAIL;
                if(obj)obj->Release();
            }
            op->Release();
        }
        done->Release();
        if(FAILED(hr))return hr;
        hr=client->Initialize(AUDCLNT_SHAREMODE_SHARED,
            AUDCLNT_STREAMFLAGS_LOOPBACK|AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM,
            1000000,0,&format,nullptr);
        if(SUCCEEDED(hr))hr=client->GetService(IID_PPV_ARGS(&capture));
        return FAILED(hr) ? hr : client->Start();
    }
};
API HRESULT source_open(DWORD pid,Source** out){
    if(!pid||!out)return E_INVALIDARG;
    HRESULT hr=CoInitializeEx(nullptr,COINIT_MULTITHREADED);
    if(FAILED(hr))return hr;
    auto* s=new(std::nothrow) Source;
    if(!s){CoUninitialize();return E_OUTOFMEMORY;}
    hr=s->start(pid);
    if(FAILED(hr))delete s;
    else *out=s;
    return hr;
}
API void source_close(Source* s){delete s;}
API int source_read(Source* s,BYTE* data,int capacity){
    BYTE* p=nullptr;
    UINT32 n=0;
    DWORD flags=0;
    HRESULT hr=s->capture->GetBuffer(&p,&n,&flags,nullptr,nullptr);
    if(FAILED(hr))return -1;
    if(hr==AUDCLNT_S_BUFFER_EMPTY)return 0;
    const bool fits=n<=static_cast<unsigned>(capacity/4);
    if(fits){
        if(!p||(flags&AUDCLNT_BUFFERFLAGS_SILENT))std::memset(data,0,n*4);
        else std::memcpy(data,p,n*4);
    }
    if(FAILED(s->capture->ReleaseBuffer(n))||!fits)return -1;
    return n*4;
}

API OpusEncoder* encoder_open(){
    int err;
    auto* enc=opus_encoder_create(48000,2,OPUS_APPLICATION_AUDIO,&err);
    if(enc){
        opus_encoder_ctl(enc,OPUS_SET_BITRATE(96000));
        opus_encoder_ctl(enc,OPUS_SET_COMPLEXITY(5));
    }
    return enc;
}
API void encoder_close(OpusEncoder* e){opus_encoder_destroy(e);}
API int encode_audio(OpusEncoder* e,const short* pcm,BYTE* out){
    return opus_encode(e,pcm,frames,out,900);
}
API OpusDecoder* decoder_open(){
    int err;
    return opus_decoder_create(48000,2,&err);
}
API void decoder_close(OpusDecoder* d){opus_decoder_destroy(d);}
API int decode_audio(OpusDecoder* d,const BYTE* data,int len,short* pcm){
    if(len<0||len>900)return -1;
    if(len && opus_packet_get_nb_samples(data,len,48000)!=frames)return -1;
    return opus_decode(d,len?data:nullptr,len,pcm,frames,0);
}

struct Output {
    HWAVEOUT device=nullptr;
    WAVEHDR headers[5]={};
    short samples[5][block];
    unsigned next=0;
};
API Output* output_open(){
    auto* o=new(std::nothrow) Output;
    if(o&&waveOutOpen(&o->device,WAVE_MAPPER,&format,0,0,CALLBACK_NULL)!=MMSYSERR_NOERROR){
        delete o;return nullptr;
    }
    return o;
}
API int output_write(Output* o,const short* pcm,int volume){
    WAVEHDR& h=o->headers[o->next];
    if(h.dwFlags&WHDR_INQUEUE)return 0;
    short* buf=o->samples[o->next];
    if(!(h.dwFlags&WHDR_PREPARED)){
        h.lpData=reinterpret_cast<char*>(buf);h.dwBufferLength=sizeof(o->samples[0]);
        if(waveOutPrepareHeader(o->device,&h,sizeof(h)))return -1;
    }
    if(volume<0||volume>100)return -1;
    for(int i=0;i<block;i++)buf[i]=static_cast<short>(pcm[i]*volume/100);
    if(waveOutWrite(o->device,&h,sizeof(h)))return -1;
    o->next=(o->next+1)%5;
    return 1;
}
API void output_close(Output* o){
    waveOutReset(o->device);
    for(auto& h:o->headers)
        if(h.dwFlags&WHDR_PREPARED)waveOutUnprepareHeader(o->device,&h,sizeof(h));
    waveOutClose(o->device);
    delete o;
}
