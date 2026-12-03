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
static HWND foregroundWindow;

static HWND WINAPI testForegroundWindow(void)
{
    return foregroundWindow;
}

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
#define GetForegroundWindow testForegroundWindow
#include "../scarlet-lightgun.c"

static void expectEvent(unsigned index, unsigned player, enum GunEvent kind)
{
    assert(index < eventCount);
    assert(events[index].player == player);
    assert(events[index].kind == kind);
}

int main(void)
{
    SetEnvironmentVariableW(L"SCARLET_GUN_MODE", L"Gamepad");
    SetEnvironmentVariableW(L"SCARLET_GUN_RELOAD", L"0");
    readEnvironment();
    assert(gamepadMode && gunMode && !rawMode && reloadEnabled);
    gameWindow = CreateWindowW(L"STATIC", L"", WS_POPUP, 0, 0, 1000, 600, NULL, NULL, NULL, NULL);
    assert(gameWindow);
    assert(SetWindowSubclass(gameWindow, gameProc, 1, 0));

    cursorShape=LoadCursor(NULL,IDC_ARROW);
    updateGamepadCursor(true);
    assert(cursorCount == -1 && cursorHideCalls == 1 && !cursorShape);
    updateGamepadCursor(true);
    assert(cursorCount == -1 && cursorHideCalls == 1);
    updateGamepadCursor(false);
    assert(cursorCount == 0 && cursorHideCalls == 0);

    connected[1] = connected[3] = true;
    updateGamepads(false);
    assert(gamepads[0].index == 1 && gamepads[1].index == 3);
    assert(guns[0].point.x == 500 && guns[0].point.y == 300);
    assert(eventCount == 2);
    expectEvent(0, 0, SCREEN_IN);
    expectEvent(1, 1, SCREEN_IN);

    eventCount = 0;
    RECT viewport = {0, 0, 1000, 600};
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
    for (unsigned i=0; i<MAX_CREDITS+1; ++i) insertCredit();
    assert(ScarletGetCredit(NULL) == MAX_CREDITS && !ScarletGetAddableCoin(NULL));

    creditMode = CREDIT_BUDGET;
    creditBalance = 2;
    SendMessageW(gameWindow, WM_KEYDOWN, '5', 1);
    assert(ScarletGetCredit(NULL) == 2 && !ScarletGetAddableCoin(NULL));
    assert(ScarletPayGameCost(NULL,0,2) && !ScarletPayGameCost(NULL,1,1));

    SetEnvironmentVariableW(L"SCARLET_MOUSE_RIGHT_CLICK_RELOAD", L"1");
    readEnvironment();
    assert(!mouseRightClickReload && gamepadMode);
    SetEnvironmentVariableW(L"SCARLET_GUN_MODE", L"Mouse");
    SetEnvironmentVariableW(L"SCARLET_MOUSE_RIGHT_CLICK_RELOAD", L"0");
    readEnvironment();
    foregroundWindow = gameWindow;
    SendMessageW(gameWindow, WM_RBUTTONDOWN, MK_RBUTTON, MAKELPARAM(100, 100));
    assert(!mouseRightClickReload && !mouseReloadHeld && !mouseReloadPending);
    SetEnvironmentVariableW(L"SCARLET_MOUSE_RIGHT_CLICK_RELOAD", L"1");
    readEnvironment();
    assert(mouseRightClickReload && !gunMode);
    SendMessageW(gameWindow, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(100, 100));
    assert(!mouseReloadPending);
    SendMessageW(gameWindow, WM_RBUTTONDOWN, MK_RBUTTON, MAKELPARAM(100, 100));
    assert(mouseReloadHeld && mouseReloadPending);
    mouseReloadPending = false;
    SendMessageW(gameWindow, WM_RBUTTONDBLCLK, MK_RBUTTON, MAKELPARAM(100, 100));
    assert(mouseReloadHeld && !mouseReloadPending);
    SendMessageW(gameWindow, WM_RBUTTONUP, 0, MAKELPARAM(100, 100));
    SendMessageW(gameWindow, WM_RBUTTONDBLCLK, MK_RBUTTON, MAKELPARAM(100, 100));
    assert(mouseReloadHeld && mouseReloadPending);
    SendMessageW(gameWindow, WM_KILLFOCUS, 0, 0);
    assert(!mouseReloadHeld && !mouseReloadPending);
    foregroundWindow = NULL;
    SendMessageW(gameWindow, WM_RBUTTONDOWN, MK_RBUTTON, MAKELPARAM(100, 100));
    assert(!mouseReloadHeld && !mouseReloadPending);

    DestroyWindow(gameWindow);
    puts("PASS: XInput, cursor, credits and opt-in Mouse right-click input");
    return 0;
}
