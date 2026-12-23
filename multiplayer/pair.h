/* This code runs only in the isolated lab DLL. No network or waiting on the UE game thread. */
static volatile LONG *pair;
static bool pairEnabled;
static void openPair(void) {
    wchar_t name[100];
    DWORD size=GetEnvironmentVariableW(L"SCARLET_PAIR",name,ARRAYSIZE(name));
    if (!size || size>=ARRAYSIZE(name) || wcsncmp(name,L"Local\\ScarletPair-",18)) return;
    pairEnabled=true;
    HANDLE h=OpenFileMappingW(FILE_MAP_WRITE|FILE_MAP_READ,FALSE,name);
    if(!h)return;
    pair=MapViewOfFile(h,FILE_MAP_READ|FILE_MAP_WRITE,0,0,64);
    CloseHandle(h);
}
static uint32_t sampleGun(void) {
    RECT rect;
    POINT pos;
    if(GetForegroundWindow()!=gameWindow || !GetCursorPos(&pos) ||
       !ScreenToClient(gameWindow,&pos) || !GetClientRect(gameWindow,&rect) ||
       !rect.right || !rect.bottom)return 0;
    unsigned bits=0;
    if(PtInRect(&rect,pos)) {
        bits=1;
        if(GetAsyncKeyState(VK_LBUTTON)&0x8000)bits|=2;
        if(GetAsyncKeyState(VK_RBUTTON)&0x8000)bits|=4;
        if(GetAsyncKeyState(VK_MBUTTON)&0x8000)bits|=8;
    }
    if(GetAsyncKeyState(VK_RETURN)&0x8000)bits|=16;
    return bits | (bits&1 ? ((uint32_t)pos.x*4096/rect.right)<<5 |
                           ((uint32_t)pos.y*4096/rect.bottom)<<17 : 0);
}
static void setPairGun(unsigned p, uint32_t v, RECT r) {
    POINT pt={(LONG)(((v>>5)&4095)*r.right/4096),(LONG)(((v>>17)&4095)*r.bottom/4096)};
    driverReload(p,(v&8)!=0);
    if(v&1)aim(p,pt);else screen(p,false);
    press(p,FIRE_DOWN,(v&2)!=0);
    press(p,SELECT_DOWN,(v&4)!=0);
    press(p,START_DOWN,(v&16)!=0);
}
static void pollPair(void) {
    static ULONGLONG updated;
    static uint32_t words[2], heldOnLoss[2];
    static LONG seen;
    if(!pair)return;
    if(pair[8]) {PostMessageW(gameWindow,WM_CLOSE,0,0);return;}
    InterlockedExchange(&pair[4],(LONG)sampleGun());
    RECT rect;
    if(!renderClientRect(gameWindow,&rect) || rect.right<=0 || rect.bottom<=0)return;
    LONG seq=InterlockedCompareExchange(&pair[0],0,0);
    if(seq!=seen) {
        words[0]=(uint32_t)pair[1]; words[1]=(uint32_t)pair[2];
        seen=seq; updated=GetTickCount64();
    }
    /* A delayed sample after a stall cannot create a new rising edge
       on an already-held trigger. Require a release for that button. */
    for(unsigned p=0;p<2;++p) {
        if(GetTickCount64()-updated>350){
            heldOnLoss[p] |= words[p]&30u;
            words[p]=0;
        } else if (seq!=0) {
            heldOnLoss[p] &= words[p];
        }
        setPairGun(p,words[p] & ~heldOnLoss[p],rect);
    }
    pair[5]=secondPlayerIsActive;
    pair[6]=(LONG)(words[0]&~heldOnLoss[0]&31);
    pair[7]=(LONG)(words[1]&~heldOnLoss[1]&31);
    InterlockedIncrement(&pair[9]);
    InterlockedExchange(&pair[3],seen);
}
