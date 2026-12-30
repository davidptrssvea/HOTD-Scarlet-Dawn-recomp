"""Windows launcher regression for #28. Only dismiss our own test error dialog."""
from ctypes import WinDLL, byref, wintypes as w
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

root = Path(__file__).resolve().parents[1]
user = WinDLL("user32", use_last_error=True)
user.GetWindowThreadProcessId.argtypes = [w.HWND, w.LPDWORD]
user.FindWindowExW.argtypes = [w.HWND, w.HWND, w.LPCWSTR, w.LPCWSTR]
user.FindWindowExW.restype = w.HWND
user.PostMessageW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM]


def run(case, script, fail):
    with tempfile.TemporaryDirectory(prefix="Scarlet startup ") as name:
        d = Path(name)
        exe = shutil.copyfile(root / "Play Scarlet Dawn.exe", d / "Play Scarlet Dawn.exe")
        (d / "scarlet-menu.ps1").write_text(script, encoding="ascii")
        dialogs = set()
        with subprocess.Popen([exe], cwd=d) as child:
            deadline = time.monotonic() + 30
            while child.poll() is None:
                if time.monotonic() >= deadline:
                    child.terminate()
                    raise TimeoutError(case)
                hwnd = None
                while True:
                    hwnd = user.FindWindowExW(None, hwnd, "#32770", "Scarlet Dawn")
                    if not hwnd:
                        break
                    pid = w.DWORD()
                    user.GetWindowThreadProcessId(hwnd, byref(pid))
                    if pid.value == child.pid:
                        dialogs.add(hwnd)
                        user.PostMessageW(hwnd, 0x10, 0, 0)
                        break
                time.sleep(0.1)
        logs = list(d.glob("Local/Logs/Launcher-*.log"))
        assert (child.returncode != 0) == fail, case
        assert len(logs) == len(dialogs) == int(fail), case
        if fail:
            assert "Scarlet startup fixture" in logs[0].read_text(encoding="utf-8-sig"), case
        print("PASS", case)


if __name__ == "__main__":
    run("normal menu exit", "exit 0", False)
    run("startup failure", "throw 'Scarlet startup fixture'", True)
