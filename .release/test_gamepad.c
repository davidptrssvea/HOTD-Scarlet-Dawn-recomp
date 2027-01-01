#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <xinput.h>
#include <assert.h>
#include <stdbool.h>
#include <stdio.h>

static XINPUT_STATE samples[XUSER_MAX_COUNT];
static bool connected[XUSER_MAX_COUNT];
static ULONGLONG clockMs;
static int cursorCount;
static HCURSOR cursorShape;

static int WINAPI testShowCursor(BOOL show)
{
    return cursorCount += show ? 1 : -1;
}

static BOOL WINAPI testCursorInfo(PCURSORINFO info)
{
    info->flags=cursorCount < 0 ? 0 : CURSOR_SHOWING;
    return TRUE;
}

static BOOL WINAPI testCursorPos(LPPOINT point)
{
    *point=(POINT){10,10};
    return TRUE;
}

static HCURSOR WINAPI testSetCursor(HCURSOR shape)
{
    HCURSOR previous=cursorShape;
    cursorShape=shape;
    return previous;
}

static DWORD WINAPI testGetState(DWORD index, XINPUT_STATE *state)
{
    if (!connected[index]) return ERROR_DEVICE_NOT_CONNECTED;
    *state = samples[index];
    return ERROR_SUCCESS;
}

static ULONGLONG WINAPI testGetTickCount(void)
{
    return clockMs;
}

#define XInputGetState testGetState
#define GetTickCount64 testGetTickCount
#define ShowCursor testShowCursor
#define GetCursorInfo testCursorInfo
#define GetCursorPos testCursorPos
#define SetCursor testSetCursor
static HWND foregroundWindow;
#define GetForegroundWindow() foregroundWindow
#include "../scarlet-lightgun.c"

static void expectEvent(unsigned index, unsigned player, enum GunEvent kind)
{
    assert(index < eventCount);
    assert(events[index].player == player);
    assert(events[index].kind == kind);
}

static void testMixed(unsigned mouse)
{
    const unsigned pad=1-mouse;
    SetEnvironmentVariableW(L"SCARLET_GUN_MODE", mouse ? L"GamepadMouse" : L"MouseGamepad");
    SetEnvironmentVariableW(L"SCARLET_MOUSE_R",L"Reload");
    SetEnvironmentVariableW(L"SCARLET_MOUSE_RIGHT",mouse ? L"Reload" : L"Default");
    SetEnvironmentVariableW(L"SCARLET_MOUSE_MIDDLE",mouse ? L"Weapon" : L"Default");
    readEnvironment();
    assert(mixedMode && gamepadMode && usesMouse(mouse) && !usesMouse(pad));
    for(unsigned i=0;i<2;++i) gamepads[i]=(struct Gamepad){.index=XUSER_MAX_COUNT};
    ZeroMemory(samples,sizeof samples);
    ZeroMemory(connected,sizeof connected);
    eventCount=0;
    clockMs+=1000;
    connected[1]=connected[3]=true;
    updateGamepads(false);
    assert(gamepads[pad].index==1 && gamepads[mouse].index==XUSER_MAX_COUNT);
    assert(eventCount==1);
    expectEvent(0,pad,SCREEN_IN);
    LPARAM xy=MAKELPARAM(128,236);
    SendMessageW(gameWindow,WM_MOUSEMOVE,0,xy);
    expectEvent(1,mouse,SCREEN_IN);
    eventCount=0;
    SendMessageW(gameWindow,WM_KEYDOWN,'1'+mouse,1);
    SendMessageW(gameWindow,WM_KEYDOWN,'1'+mouse,1L<<30);
    SendMessageW(gameWindow,WM_KEYUP,'1'+mouse,0);
    samples[1].Gamepad.wButtons=XINPUT_GAMEPAD_START;
    updateGamepads(false);
    samples[1].Gamepad.wButtons=0;
    updateGamepads(false);
    assert(eventCount==4);
    expectEvent(0,mouse,START_DOWN);
    expectEvent(1,mouse,START_UP);
    expectEvent(2,pad,START_DOWN);
    expectEvent(3,pad,START_UP);
    eventCount=0;
    SendMessageW(gameWindow,WM_LBUTTONDOWN,MK_LBUTTON,xy);
    samples[1].Gamepad.bRightTrigger=255;
    updateGamepads(false);
    expectEvent(0,mouse,FIRE_DOWN);
    expectEvent(1,pad,FIRE_DOWN);
    assert(events[0].point.x==128 && events[0].point.y==236);
    assert(events[1].point.x==500 && events[1].point.y==300);
    connected[1]=false;
    updateGamepads(false);
    expectEvent(2,pad,FIRE_UP);
    assert(guns[mouse].trigger && !guns[pad].trigger);
    clockMs+=1000;
    updateGamepads(false);
    assert(gamepads[pad].index==3 && gamepads[mouse].index==XUSER_MAX_COUNT);
    SendMessageW(gameWindow,WM_LBUTTONUP,0,xy);
    eventCount=0;
    samples[3].Gamepad.wButtons=XINPUT_GAMEPAD_X;
    updateGamepads(false);
    samples[3].Gamepad.wButtons=XINPUT_GAMEPAD_Y;
    updateGamepads(false);
    samples[3].Gamepad.wButtons=0;
    updateGamepads(false);
    assert(eventCount==4);
    expectEvent(0,pad,SCREEN_OUT);
    expectEvent(1,pad,SCREEN_IN);
    expectEvent(2,pad,SELECT_DOWN);
    expectEvent(3,pad,SELECT_UP);
    assert(guns[mouse].inside && guns[mouse].point.x==128 && guns[mouse].point.y==236);
    eventCount=0;
    SendMessageW(gameWindow,WM_RBUTTONDOWN,MK_RBUTTON,xy);
    SendMessageW(gameWindow,WM_RBUTTONUP,0,xy);
    SendMessageW(gameWindow,WM_MBUTTONDOWN,MK_MBUTTON,xy);
    SendMessageW(gameWindow,WM_MBUTTONUP,0,xy);
    SendMessageW(gameWindow,WM_KEYDOWN,'R',1);
    SendMessageW(gameWindow,WM_KEYDOWN,'R',1L<<30);
    SendMessageW(gameWindow,WM_KEYUP,'R',0);
    assert(eventCount==6);
    expectEvent(0,mouse,mouse?SCREEN_OUT:SELECT_DOWN);
    expectEvent(1,mouse,mouse?SCREEN_IN:SELECT_UP);
    expectEvent(2,mouse,mouse?SELECT_DOWN:SCREEN_OUT);
    expectEvent(3,mouse,mouse?SELECT_UP:SCREEN_IN);
    expectEvent(4,mouse,SCREEN_OUT);
    expectEvent(5,mouse,SCREEN_IN);
    foregroundWindow=NULL;
    SendMessageW(gameWindow,WM_LBUTTONDOWN,MK_LBUTTON,xy);
    SendMessageW(gameWindow,WM_KEYDOWN,'R',1);
    assert(eventCount==6 && !guns[mouse].trigger);
    foregroundWindow=gameWindow;
}

int main(void)
{
    SetEnvironmentVariableW(L"SCARLET_GUN_MODE", L"Gamepad");
    SetEnvironmentVariableW(L"SCARLET_GUN_RELOAD", L"0");
    SetEnvironmentVariableW(L"SCARLET_INVERT_Y_P1", L"0");
    SetEnvironmentVariableW(L"SCARLET_INVERT_Y_P2", L"1");
    readEnvironment();
    assert(!invertAimY[0] && invertAimY[1]);
    assert(gamepadMode && gunMode && !rawMode && reloadEnabled);
    gameWindow = CreateWindowW(L"STATIC", L"", WS_POPUP, 0, 0, 1000, 600, NULL, NULL, NULL, NULL);
    assert(gameWindow);
    foregroundWindow=gameWindow;
    assert(SetWindowSubclass(gameWindow, gameProc, 1, 0));

    cursorShape=LoadCursor(NULL,IDC_ARROW);
    updateGamepadCursor(true);
    assert(cursorCount == -1 && cursorHideCalls == 1 && !cursorShape);
    updateGamepadCursor(true);
    assert(cursorCount == -1 && cursorHideCalls == 1);
    updateGamepadCursor(false);
    assert(cursorCount == 0 && cursorHideCalls == 0);

    gamepadMode=false;
    hideNativeCursor=true;
    updateGamepadCursor(true);
    assert(cursorCount==-1);
    hideNativeCursor=false;
    updateGamepadCursor(true);
    assert(cursorCount==0);
    gamepadMode=true;
    connected[1] = connected[3] = true;
    updateGamepads(false);
    assert(gamepads[0].index == 1 && gamepads[1].index == 3);
    assert(guns[0].point.x == 500 && guns[0].point.y == 300);
    assert(eventCount == 2);
    expectEvent(0, 0, SCREEN_IN);
    expectEvent(1, 1, SCREEN_IN);

    eventCount = 0;
    RECT viewport = {0, 0, 1000, 600};
    assert(!absoluteAim[0] && !absoluteAim[1]);
    for (unsigned p=0; p<2; ++p) {
        absoluteAim[p]=true;
        for (unsigned right=0; right<2; ++right) {
            XINPUT_GAMEPAD stick={0};
            if (right) { stick.sThumbRX=24000; stick.sThumbRY=24000; }
            else { stick.sThumbLX=24000; stick.sThumbLY=24000; }
            applyGamepad(p,&stick,&viewport,0);
            assert(guns[p].point.x==999 && guns[p].point.y==(p ? 599 : 0));
            stick=(XINPUT_GAMEPAD){.sThumbLX=-32768};
            applyGamepad(p,&stick,&viewport,0.05);
            assert(guns[p].point.x==0 && guns[p].point.y==300);
            stick=(XINPUT_GAMEPAD){.sThumbRY=20000};
            applyGamepad(p,&stick,&viewport,0);
            LONG y=guns[p].point.y;
            assert(p ? y>300 : y<300);
            applyGamepad(p,&stick,&viewport,0.05);
            assert(guns[p].point.y==y);
            applyGamepad(p,&(XINPUT_GAMEPAD){.sThumbLX=3000},&viewport,0.05);
            assert(guns[p].point.x==500 && guns[p].point.y==300);
        }
        assert(!linearAim[0] && !linearAim[1]);
        linearAim[p]=true;
        for (unsigned right=0; right<2; ++right) {
            for (int i=-4; i<=4; ++i) {
                SHORT v=(SHORT)(i==4 ? 32767 : i*8192);
                XINPUT_GAMEPAD sample={0};
                if (right) { sample.sThumbRX=v; sample.sThumbRY=v; }
                else { sample.sThumbLX=v; sample.sThumbLY=v; }
                applyGamepad(p,&sample,&viewport,0.05);
                assert(labs(guns[p].point.x-(LONG)(499.5+i*124.875+0.5))<=1);
                assert(labs(guns[p].point.y-(LONG)(299.5+(p ? i : -i)*74.875+0.5))<=1);
            }
        }
        applyGamepad(p,&(XINPUT_GAMEPAD){.sThumbLX=3000},&viewport,0);
        assert(guns[p].point.x==545 && guns[p].point.y==300);
        applyGamepad(p,&(XINPUT_GAMEPAD){.sThumbLX=3000,.sThumbLY=32767},&viewport,0);
        assert(guns[p].point.x==545 && guns[p].point.y==(p ? 599 : 0));
        absoluteAim[p]=false;
        applyGamepad(p,&(XINPUT_GAMEPAD){.sThumbLX=3000},&viewport,0.05);
        assert(guns[p].point.x==545);
        linearAim[p]=false;
        applyGamepad(p,&(XINPUT_GAMEPAD){0},&viewport,0);
        gamepads[p].x=500;
        gamepads[p].y=300;
        assert(!absoluteAim[1-p]);
    }
    for (unsigned p=0; p<2; ++p) {
        for (int stick=0; stick<2; ++stick) {
            XINPUT_GAMEPAD vertical={0};
            if (stick) vertical.sThumbRY=32767; else vertical.sThumbLY=32767;
            applyGamepad(p,&vertical,&viewport,0.05);
            assert(p ? guns[p].point.y>300 : guns[p].point.y<300);
            gamepads[p].y=300;
            applyGamepad(p,&(XINPUT_GAMEPAD){0},&viewport,0.05);
        }
    }
    XINPUT_GAMEPAD motion = {.sThumbLX=3000, .sThumbLY=-4000};
    applyGamepad(0, &motion, &viewport, 0.05);
    assert(guns[0].point.x == 500 && guns[0].point.y == 300);
    motion.sThumbRX = 32767;
    motion.sThumbRY = 32767;
    applyGamepad(0, &motion, &viewport, 0.05);
    assert(guns[0].point.x > 500 && guns[0].point.y < 300);
    for (int tick=0; tick<30; ++tick) applyGamepad(0, &motion, &viewport, 0.05);
    assert(guns[0].point.x == 999 && guns[0].point.y == 0);
    assert(guns[1].point.x == 500 && guns[1].point.y == 300);
    assert(eventCount == 0);

    samples[1].Gamepad.bRightTrigger = XINPUT_GAMEPAD_TRIGGER_THRESHOLD;
    updateGamepads(false);
    assert(eventCount == 0);
    samples[1].Gamepad.bRightTrigger++;
    samples[3].Gamepad.wButtons = XINPUT_GAMEPAD_START;
    updateGamepads(false);
    assert(eventCount == 2);
    expectEvent(0, 0, FIRE_DOWN);
    expectEvent(1, 1, START_DOWN);
    eventCount = 0;
    samples[1].Gamepad.bRightTrigger = 0;
    samples[1].Gamepad.wButtons = XINPUT_GAMEPAD_A;
    updateGamepads(false);
    assert(eventCount == 0);

    samples[1].Gamepad.wButtons |= XINPUT_GAMEPAD_X;
    samples[3].Gamepad.wButtons = XINPUT_GAMEPAD_RIGHT_SHOULDER;
    updateGamepads(false);
    assert(eventCount == 4);
    expectEvent(0, 0, FIRE_UP);
    expectEvent(1, 0, SCREEN_OUT);
    expectEvent(2, 1, SELECT_DOWN);
    expectEvent(3, 1, START_UP);
    eventCount = 0;
    updateGamepads(false);
    assert(eventCount == 1);
    expectEvent(0, 0, SCREEN_IN);
    assert(!guns[0].trigger);

    SendMessageW(gameWindow, WM_KILLFOCUS, 0, 0);
    assert(clearButtons && !guns[0].trigger && !guns[1].selecting);
    updateGamepads(false);
    assert(eventCount == 2);
    expectEvent(0, 0, SCREEN_IN);
    expectEvent(1, 1, SCREEN_IN);

    eventCount = 0;
    samples[1].Gamepad.wButtons = 0;
    updateGamepads(false);
    samples[1].Gamepad.bRightTrigger = 255;
    updateGamepads(false);
    connected[1] = false;
    updateGamepads(false);
    assert(eventCount == 2);
    expectEvent(0, 0, FIRE_DOWN);
    expectEvent(1, 0, FIRE_UP);
    assert(gamepads[0].index == XUSER_MAX_COUNT && gamepads[1].index == 3);
    eventCount = 0;
    clockMs += 1000;
    connected[0] = true;
    samples[0].Gamepad.wButtons = XINPUT_GAMEPAD_START;
    updateGamepads(false);
    assert(gamepads[0].index == 0 && gamepads[1].index == 3);
    assert(eventCount == 1);
    expectEvent(0, 0, SCREEN_IN);

    eventCount = 0;
    samples[0].Gamepad.wButtons = XINPUT_GAMEPAD_BACK;
    updateGamepads(false);
    assert(pauseRequested && eventCount == 0);

    SendMessageW(gameWindow, WM_KEYDOWN, '5', 1);
    assert(creditMode == FREE_PLAY && creditBalance == 0);

    creditMode = MANUAL_CREDITS;
    SendMessageW(gameWindow, WM_KEYDOWN, '5', 1);
    SendMessageW(gameWindow, WM_KEYDOWN, '5', (1L << 30) | 1);
    SendMessageW(gameWindow, WM_KEYUP, '5', (1L << 30) | 1);
    assert(ScarletGetCredit(NULL) == 1);
    samples[3].Gamepad.wButtons = XINPUT_GAMEPAD_LEFT_THUMB;
    updateGamepads(false);
    updateGamepads(false);
    assert(ScarletGetCredit(NULL) == 2);
    assert(ScarletGetGameCost(NULL,0) == 1 && ScarletGetGameCost(NULL,1) == 1);
    assert(!ScarletPayGameCost(NULL,0,-1) && !ScarletPayGameCost(NULL,0,3));
    assert(ScarletPayGameCost(NULL,0,1) && ScarletPayGameCost(NULL,1,1));
    assert(ScarletIsZeroCredit(NULL) && !ScarletIsGameCostEnough(NULL,1,1));
    for (coinsPerCredit=1; coinsPerCredit<=4; ++coinsPerCredit) {
        for (unsigned i=1;i<coinsPerCredit;++i) {
            insertCredit();
            assert(ScarletIsZeroCredit(NULL));
        }
        insertCredit();
        assert(ScarletGetCredit(NULL)==1 && !partialCoins);
        assert(ScarletPayGameCost(NULL,0,1));
    }
    coinsPerCredit=1;
    for (unsigned i=0; i<MAX_CREDITS+1; ++i) insertCredit();
    coinsPerCredit=2;
    insertCredit();
    assert(partialCoins==0);
    assert(ScarletGetCredit(NULL) == MAX_CREDITS && !ScarletGetAddableCoin(NULL));

    creditMode = CREDIT_BUDGET;
    creditBalance = 2;
    SendMessageW(gameWindow, WM_KEYDOWN, '5', 1);
    assert(ScarletGetCredit(NULL) == 2 && !ScarletGetAddableCoin(NULL));
    assert(ScarletPayGameCost(NULL,0,2) && !ScarletPayGameCost(NULL,1,1));

    testMixed(0);
    testMixed(1);
    puts("PASS: mixed co-op both orders, independent input and reconnect");
    DestroyWindow(gameWindow);
    puts("PASS: XInput, cursor, credit input, shared balance and credit limits");
    return 0;
}
