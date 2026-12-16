#!/usr/bin/env python3
"""Verify that the original native launcher and Flutter plugin runtime are unchanged."""
import subprocess
import sys
import zipfile
from pathlib import Path

def check(apk, original, aapt):
    with zipfile.ZipFile(apk) as candidate, zipfile.ZipFile(original) as base:
        assert candidate.testzip() is None
        assert candidate.read('classes.dex') == base.read('classes.dex')
        assert 'classes2.dex' not in candidate.namelist(), 'No secondary Android code is needed'
        for entry in base.namelist():
            if entry.startswith('lib/') and entry.endswith('.so') and not entry.endswith('/libapp.so'):
                assert base.read(entry) == candidate.read(entry), entry
    output = subprocess.check_output([aapt, 'dump', 'badging', apk], text=True)
    assert "launchable-activity: name='com.ryanheise.audioservice.AudioServiceActivity'" in output
    assert "name='com.lokify.music.v12'" in output
    print('Startup ABI: original executable launcher and all native plugins; no secondary Android code.')


if __name__ == '__main__':
    check(*(str(Path(arg)) for arg in sys.argv[1:4]))
