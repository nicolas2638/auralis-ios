"""Inspect the production APK through Android accessibility, with no account."""
from pathlib import Path
import re, subprocess, time, xml.etree.ElementTree as ET

def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=25)

def snap(index):
    Path(f'check-{index}.png').write_bytes(adb('exec-out', 'screencap', '-p'))

def locate(text):
    strings=[]
    for _ in range(7):
        time.sleep(2)
        try:
            adb('shell', 'uiautomator', 'dump', '/sdcard/check.xml')
            tree=ET.fromstring(adb('exec-out', 'cat', '/sdcard/check.xml'))
        except (ET.ParseError, subprocess.SubprocessError):
            continue
        strings=[]
        for node in tree.iter('node'):
            label=node.get('text') or node.get('content-desc','')
            if label: strings.append(label[:48])
            if text.casefold() in label.casefold():
                x,y,r,b=map(int,re.findall(r'\d+',node.get('bounds')))
                return str((x+r)//2),str((y+b)//2)
    snap("error")
    raise AssertionError((text,strings[:28]))

point=locate('Studio')
snap(1)
adb('shell','input','tap',*point)
locate('DJ personnel')
locate('Mode voiture')
locate('Paroles')
locate('Basses')
snap(2)
adb('shell','input','swipe','550','1460','550','705','560')
locate('Reconnaître')
point=locate('Préréglages')
snap(3)
adb('shell','input','tap',*point)
locate('Basses profondes')
locate('Voix claires')
snap(4)
print("Auralis booted, library and Studio verified via UI Automator.")

