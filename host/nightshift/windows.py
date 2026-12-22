"""Windows-only input safety check and suspend. Never changes performance settings."""
import ctypes
import os

class LASTINPUTINFO(ctypes.Structure):
    _fields_ = [("cbSize", ctypes.c_uint), ("dwTime", ctypes.c_uint)]

def input_marker() -> int | None:
    if os.name != "nt":
        return None
    info = LASTINPUTINFO(ctypes.sizeof(LASTINPUTINFO), 0)
    if not ctypes.windll.user32.GetLastInputInfo(ctypes.byref(info)):
        return None
    return int(info.dwTime)

def sleep():
    if os.name != "nt":
        raise RuntimeError("Sleep is supported on Windows only")
    # Suspend / not hibernate / allow configured wake sources.
    func = ctypes.windll.powrprof.SetSuspendState
    func.argtypes = [ctypes.c_ubyte, ctypes.c_ubyte, ctypes.c_ubyte]
    func.restype = ctypes.c_ubyte
    if not func(0, 0, 0):
        raise OSError("SetSuspendState failed")
