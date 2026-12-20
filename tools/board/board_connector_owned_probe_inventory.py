"""Read-only inventory of this task's Godot probe processes."""
import ctypes as c
from ctypes import wintypes as w
import json
import re
from pathlib import Path
class Entry(c.Structure):
    _fields_ = [('dwSize', w.DWORD), ('cntUsage', w.DWORD), ('pid', w.DWORD),
                ('heap', c.c_size_t), ('module', w.DWORD), ('threads', w.DWORD),
                ('parent', w.DWORD), ('priority', w.LONG), ('flags', w.DWORD),
                ('name', w.WCHAR*260)]

class Unicode(c.Structure):
    _fields_ = [('length', w.USHORT), ('maximum', w.USHORT), ('buffer', c.c_void_p)]


def main():
    kernel = c.WinDLL('kernel32', use_last_error=True)
    native = c.WinDLL('ntdll')
    kernel.CreateToolhelp32Snapshot.restype = kernel.OpenProcess.restype = c.c_void_p
    kernel.CloseHandle.argtypes = [c.c_void_p]
    kernel.Process32FirstW.argtypes = kernel.Process32NextW.argtypes = [c.c_void_p, c.POINTER(Entry)]
    kernel.QueryFullProcessImageNameW.argtypes = [c.c_void_p, w.DWORD, w.LPWSTR, c.POINTER(w.DWORD)]
    native.NtQueryInformationProcess.argtypes = [c.c_void_p, w.ULONG, c.c_void_p, w.ULONG, c.POINTER(w.ULONG)]
    snapshot = kernel.CreateToolhelp32Snapshot(2, 0)
    entry = Entry(); entry.dwSize = c.sizeof(entry)
    more = kernel.Process32FirstW(snapshot, c.byref(entry))
    result = []
    while more:
        if entry.name.lower().startswith('godot'):
            handle = kernel.OpenProcess(4096, False, entry.pid)
            if handle:
                image, size = c.create_unicode_buffer(2048), w.DWORD(2048)
                if kernel.QueryFullProcessImageNameW(handle, 0, image, c.byref(size)) and image.value.lower().startswith('c:\\godot\\'):
                    needed = w.ULONG()
                    native.NtQueryInformationProcess(handle, 60, None, 0, c.byref(needed))
                    if needed.value:
                        buffer = c.create_string_buffer(needed.value)
                        if native.NtQueryInformationProcess(handle, 60, buffer, needed.value, c.byref(needed)) == 0:
                            value = Unicode.from_buffer(buffer)
                            command = c.wstring_at(value.buffer, value.length//2)
                            if any(prefix in command for prefix in ('board_connector_','board_prepared_','board_persistent_','board_optimizer_')) and 'tyrants of the underdark godot' in command:
                                audit = re.search(r'audit_id=([0-9a-f]{32})', command)
                                script = re.search(r'(board_(?:connector|prepared|persistent|optimizer)_[a-z0-9_]+\.gd)', command)
                                mailbox = re.search(r'sector_inputs/frontier_sessions/([0-9a-f]{32})', command.replace('\\', '/'))
                                result.append({'pid': int(entry.pid), 'parent': int(entry.parent),
                                               'image': Path(image.value).name,
                                               'script': script.group(1) if script else None,
                                               'audit': audit.group(1) if audit else None,
                                               'mailbox': mailbox.group(1) if mailbox else None})
                kernel.CloseHandle(handle)
        more = kernel.Process32NextW(snapshot, c.byref(entry))
    kernel.CloseHandle(snapshot)
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
