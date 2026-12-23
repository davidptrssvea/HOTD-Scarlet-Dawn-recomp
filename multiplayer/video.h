/* Local multiplayer render callback, restricted to this instance's Unreal window.
 * Never capture the desktop, foreground window or an arbitrary window.
 * The single-slot mailbox has a separate, random, per-process mapping. */
#define COBJMACROS
#include <d3d11.h>
static volatile LONG *video;
typedef HRESULT (STDMETHODCALLTYPE *PresentFn)(IDXGISwapChain *,UINT,UINT);
static PresentFn originalPresent;
static HWND renderWindow;
static void captureFrame(IDXGISwapChain *chain) {
    static ULONGLONG next;
    static ID3D11Texture2D *staging;
    static ID3D11DeviceContext *context;
    static ID3D11Device *device;
    static D3D11_TEXTURE2D_DESC prev;
    static BOOL pending;
    const ULONGLONG now=GetTickCount64();
    if (!video || now<next || InterlockedCompareExchange(video,0,0)!=0) return;
    DXGI_SWAP_CHAIN_DESC sc;
    if (FAILED(IDXGISwapChain_GetDesc(chain,&sc)) || sc.OutputWindow!=renderWindow ||
        !IsWindow(renderWindow) || IsIconic(renderWindow)) return;
    next=now+32;
    ID3D11Texture2D *texture=NULL;
    if(FAILED(IDXGISwapChain_GetBuffer(chain,0,&IID_ID3D11Texture2D,(void**)&texture)))return;
    D3D11_TEXTURE2D_DESC d;
    ID3D11Texture2D_GetDesc(texture,&d);
    BOOL rgb=d.Format==DXGI_FORMAT_R8G8B8A8_UNORM || d.Format==DXGI_FORMAT_R8G8B8A8_UNORM_SRGB;
    const BOOL ten=d.Format==DXGI_FORMAT_R10G10B10A2_UNORM;
    video[5]=d.Width;video[6]=d.Height;video[7]=d.Format;video[8]=d.SampleDesc.Count;
    if ((!rgb && !ten && d.Format!=DXGI_FORMAT_B8G8R8A8_UNORM && d.Format!=DXGI_FORMAT_B8G8R8A8_UNORM_SRGB)
        || d.Width>1920 || d.Height>1080 || d.SampleDesc.Count!=1 || d.ArraySize!=1 || d.MipLevels!=1) {
        video[4]=-2;goto done;
    }
    ID3D11Device *current=NULL;
    ID3D11Texture2D_GetDevice(texture,&current);
    if(!current)goto done;
    if(device!=current || d.Width!=prev.Width || d.Height!=prev.Height || d.Format!=prev.Format) {
        if(context)ID3D11DeviceContext_Release(context);
        if(staging)ID3D11Texture2D_Release(staging);
        if(device)ID3D11Device_Release(device);
        context=NULL;staging=NULL;pending=FALSE;device=current;prev=d;
        ID3D11Device_GetImmediateContext(device,&context);
    } else ID3D11Device_Release(current);
    if(!context)goto done;
    if(!staging) {
        d.Usage=D3D11_USAGE_STAGING; d.BindFlags=0; d.MiscFlags=0; d.CPUAccessFlags=D3D11_CPU_ACCESS_READ;
        if(FAILED(ID3D11Device_CreateTexture2D(device,&d,NULL,&staging))) { video[4]=-3;goto done; }
    }
    if(pending) {
        D3D11_MAPPED_SUBRESOURCE mapped;
        HRESULT hr=ID3D11DeviceContext_Map(context,(ID3D11Resource*)staging,0,D3D11_MAP_READ,D3D11_MAP_FLAG_DO_NOT_WAIT,&mapped);
        if(hr==DXGI_ERROR_WAS_STILL_DRAWING)goto done;
        if(SUCCEEDED(hr)) {
            const size_t stride=d.Width*4;
            for(unsigned y=0;y<d.Height;y++) {
                const uint32_t *src=(const uint32_t*)((const uint8_t*)mapped.pData+y*mapped.RowPitch);
                uint32_t *dst=(uint32_t*)((uint8_t*)video+64+y*stride);
                if(!ten)memcpy(dst,src,stride);
                else for(unsigned x=0;x<d.Width;x++) {
                    const uint32_t px=src[x];
                    dst[x]=((px>>2)&255u)|((px>>4)&0xff00u)|((px>>6)&0xff0000u);
                }
            }
            ID3D11DeviceContext_Unmap(context,(ID3D11Resource*)staging,0);
            video[1]=d.Width;video[2]=d.Height;video[3]=rgb||ten;
            InterlockedExchange(video,1);
        }
    }
    ID3D11DeviceContext_CopyResource(context,(ID3D11Resource*)staging,(ID3D11Resource*)texture);
    pending=TRUE;
done:
    ID3D11Texture2D_Release(texture);
}
static HRESULT STDMETHODCALLTYPE gamePresent(IDXGISwapChain *swap,UINT interval,UINT flags){
    if(!(flags&DXGI_PRESENT_TEST))captureFrame(swap);
    return originalPresent(swap,interval,flags);
}
static void setupVideo(void) {
    static BOOL attempted;
    if(attempted || !pair || !gameWindow)return;
    attempted=TRUE;
    wchar_t name[100];
    DWORD size=GetEnvironmentVariableW(L"SCARLET_VIDEO",name,ARRAYSIZE(name));
    if(!size || size>=ARRAYSIZE(name) || wcsncmp(name,L"Local\\ScarletView-",18))return;
    HANDLE h=OpenFileMappingW(FILE_MAP_WRITE|FILE_MAP_READ,FALSE,name);
    if(!h)return;
    video=MapViewOfFile(h,FILE_MAP_READ|FILE_MAP_WRITE,0,0,64+1920*1080*4);
    CloseHandle(h);
    if(!video)return;
    /* Zero means that the renderer is still initializing. */
    HWND dummy=CreateWindowExW(0,L"STATIC",L"",WS_POPUP,0,0,16,16,NULL,NULL,GetModuleHandleW(NULL),NULL);
    if(!dummy){video[4]=-1;return;}
    DXGI_SWAP_CHAIN_DESC desc={0};
    desc.BufferCount=1;desc.BufferDesc.Width=desc.BufferDesc.Height=16;
    desc.BufferDesc.Format=DXGI_FORMAT_B8G8R8A8_UNORM;
    desc.BufferUsage=DXGI_USAGE_RENDER_TARGET_OUTPUT;
    desc.OutputWindow=dummy;desc.Windowed=TRUE;desc.SampleDesc.Count=1;
    IDXGISwapChain *chain=NULL;
    ID3D11Device *dev=NULL;
    if(SUCCEEDED(D3D11CreateDeviceAndSwapChain(NULL,D3D_DRIVER_TYPE_HARDWARE,NULL,0,NULL,0,D3D11_SDK_VERSION,
        &desc,&chain,&dev,NULL,NULL))) {
        DWORD protect,ignored;
        PresentFn *slot=(PresentFn*)&chain->lpVtbl->Present;
        renderWindow=gameWindow;
        originalPresent=*slot;
        if(VirtualProtect(slot,sizeof(*slot),PAGE_READWRITE,&protect)) {
            if(InterlockedCompareExchangePointer((void *volatile*)slot,(void*)gamePresent,(void*)originalPresent)==(void*)originalPresent)
                video[4]=1;
            VirtualProtect(slot,sizeof(*slot),protect,&ignored);
        }
        IDXGISwapChain_Release(chain);
        ID3D11Device_Release(dev);
    }
    if(!video[4])video[4]=-1;
    DestroyWindow(dummy);
}
