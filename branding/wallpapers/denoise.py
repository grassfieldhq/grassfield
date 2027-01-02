"""Open Image Denoise through the library Blender carries (no other dependency)."""
import ctypes as C
import glob
import os

import numpy as np

_lib = None


def _load():
    global _lib
    if _lib is None:
        import bpy
        folder = os.path.join(os.path.dirname(bpy.utils.resource_path("LOCAL")), "lib")
        _lib = C.CDLL(glob.glob(os.path.join(folder, "libOpenImageDenoise.so.*"))[0])
        for name, result, args in (
                ("oidnNewDevice", C.c_void_p, [C.c_int]), ("oidnCommitDevice", None, [C.c_void_p]),
                ("oidnNewFilter", C.c_void_p, [C.c_void_p, C.c_char_p]),
                ("oidnSetSharedFilterImage", None, [C.c_void_p, C.c_char_p, C.c_void_p, C.c_int] + [C.c_size_t] * 5),
                ("oidnSetFilterBool", None, [C.c_void_p, C.c_char_p, C.c_bool]), ("oidnCommitFilter", None, [C.c_void_p]),
                ("oidnExecuteFilter", None, [C.c_void_p]), ("oidnReleaseFilter", None, [C.c_void_p]),
                ("oidnGetDeviceError", C.c_int, [C.c_void_p, C.POINTER(C.c_char_p)])):
            f = getattr(_lib, name)
            f.restype, f.argtypes = result, args
    return _lib


def denoise(colour, albedo=None, normal=None):
    lib = _load()
    device = lib.oidnNewDevice(0)
    lib.oidnCommitDevice(device)
    f = lib.oidnNewFilter(device, b"RT")
    h, w, _ = colour.shape
    images = {b"color": colour, b"albedo": albedo, b"normal": normal, b"output": np.empty_like(colour, np.float32)}
    held = {}
    for name, image in images.items():
        if image is None:
            continue
        held[name] = np.ascontiguousarray(image, np.float32)
        lib.oidnSetSharedFilterImage(f, name, held[name].ctypes.data, 3, w, h, 0, 0, 0)   # 3: OIDN_FORMAT_FLOAT3
    lib.oidnSetFilterBool(f, b"hdr", True)
    lib.oidnCommitFilter(f)
    lib.oidnExecuteFilter(f)
    message = C.c_char_p()
    if lib.oidnGetDeviceError(device, C.byref(message)):
        raise RuntimeError(message.value.decode())
    lib.oidnReleaseFilter(f)
    return held[b"output"]
