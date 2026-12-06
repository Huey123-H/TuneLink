#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
极简 DLNA / UPnP AV 音频渲染器（Mac 端）
用途：让华为音乐的「多屏互动」把歌投到这台 Mac 上播放。

- 手机不用装任何东西（华为音乐官方支持投到第三方 DLNA 设备）
- 本机就是一个普通播放器进程，不会抢占/静音其他软件的声音
- 依赖：python3、ffplay（ffmpeg）

用法：
    python3 dlna_renderer.py                 # 默认名字 "TuneLink"
    python3 dlna_renderer.py --name 书房音响
"""

import argparse
import ipaddress
import json
import os
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import threading
import time
import urllib.request
import uuid
import xml.etree.ElementTree as ET
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DEVICE_TYPE = "urn:schemas-upnp-org:device:MediaRenderer:1"
AVT = "urn:schemas-upnp-org:service:AVTransport:1"
RCS = "urn:schemas-upnp-org:service:RenderingControl:1"
CMS = "urn:schemas-upnp-org:service:ConnectionManager:1"
SERVICE_ID = {
    AVT: "urn:upnp-org:serviceId:AVTransport",
    RCS: "urn:upnp-org:serviceId:RenderingControl",
    CMS: "urn:upnp-org:serviceId:ConnectionManager",
}

SSDP_ADDR = "239.255.255.250"
SSDP_PORT = 1900

def find_ffplay():
    for p in (shutil.which("ffplay"), "/opt/homebrew/bin/ffplay",
              "/usr/local/bin/ffplay", "/usr/bin/ffplay"):
        if p and os.path.exists(p):
            return p
    return "ffplay"


FFPLAY = find_ffplay()


def find_ffprobe():
    for p in (shutil.which("ffprobe"), "/opt/homebrew/bin/ffprobe",
              "/usr/local/bin/ffprobe", "/usr/bin/ffprobe"):
        if p and os.path.exists(p):
            return p
    return "ffprobe"


FFPROBE = find_ffprobe()


def find_mpv():
    for p in (shutil.which("mpv"), "/opt/homebrew/bin/mpv", "/usr/local/bin/mpv"):
        if p and os.path.exists(p):
            return p
    return ""


MPV = find_mpv()

SINK_PROTOCOL_INFO = ",".join([
    "http-get:*:audio/mpeg:*",
    "http-get:*:audio/mp4:*",
    "http-get:*:audio/aac:*",
    "http-get:*:audio/aacp:*",
    "http-get:*:audio/flac:*",
    "http-get:*:audio/x-flac:*",
    "http-get:*:audio/wav:*",
    "http-get:*:audio/x-wav:*",
    "http-get:*:audio/ogg:*",
    "http-get:*:audio/L16;rate=44100;channels=2:*",
    "http-get:*:application/octet-stream:*",
])

DEVICE_XML = """<?xml version="1.0" encoding="utf-8"?>
<root xmlns="urn:schemas-upnp-org:device-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <device>
    <deviceType>{device_type}</deviceType>
    <dlna:X_DLNADOC xmlns:dlna="urn:schemas-dlna-org:device-1-0">DMR-1.50</dlna:X_DLNADOC>
    <friendlyName>{name}</friendlyName>
    <manufacturer>Local</manufacturer>
    <manufacturerURL>http://localhost/</manufacturerURL>
    <modelDescription>DLNA audio renderer for macOS</modelDescription>
    <modelName>Mac Media Renderer</modelName>
    <modelNumber>1.0</modelNumber>
    <UDN>{udn}</UDN>
    <serviceList>
      <service>
        <serviceType>{avt}</serviceType>
        <serviceId>{avt_id}</serviceId>
        <SCPDURL>/AVTransport.xml</SCPDURL>
        <controlURL>/AVTransport/control</controlURL>
        <eventSubURL>/AVTransport/event</eventSubURL>
      </service>
      <service>
        <serviceType>{rcs}</serviceType>
        <serviceId>{rcs_id}</serviceId>
        <SCPDURL>/RenderingControl.xml</SCPDURL>
        <controlURL>/RenderingControl/control</controlURL>
        <eventSubURL>/RenderingControl/event</eventSubURL>
      </service>
      <service>
        <serviceType>{cms}</serviceType>
        <serviceId>{cms_id}</serviceId>
        <SCPDURL>/ConnectionManager.xml</SCPDURL>
        <controlURL>/ConnectionManager/control</controlURL>
        <eventSubURL>/ConnectionManager/event</eventSubURL>
      </service>
    </serviceList>
  </device>
</root>
"""

AVT_SCPD = """<?xml version="1.0" encoding="utf-8"?>
<scpd xmlns="urn:schemas-upnp-org:service-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <actionList>
    <action><name>SetAVTransportURI</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>CurrentURI</name><direction>in</direction><relatedStateVariable>AVTransportURI</relatedStateVariable></argument>
      <argument><name>CurrentURIMetaData</name><direction>in</direction><relatedStateVariable>AVTransportURIMetaData</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>SetNextAVTransportURI</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>NextURI</name><direction>in</direction><relatedStateVariable>NextAVTransportURI</relatedStateVariable></argument>
      <argument><name>NextURIMetaData</name><direction>in</direction><relatedStateVariable>NextAVTransportURIMetaData</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>Play</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Speed</name><direction>in</direction><relatedStateVariable>TransportPlaySpeed</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>Pause</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>Stop</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>Seek</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Unit</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_SeekMode</relatedStateVariable></argument>
      <argument><name>Target</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_SeekTarget</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>Next</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>Previous</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetTransportInfo</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>CurrentTransportState</name><direction>out</direction><relatedStateVariable>TransportState</relatedStateVariable></argument>
      <argument><name>CurrentTransportStatus</name><direction>out</direction><relatedStateVariable>TransportStatus</relatedStateVariable></argument>
      <argument><name>CurrentSpeed</name><direction>out</direction><relatedStateVariable>TransportPlaySpeed</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetPositionInfo</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Track</name><direction>out</direction><relatedStateVariable>CurrentTrack</relatedStateVariable></argument>
      <argument><name>TrackDuration</name><direction>out</direction><relatedStateVariable>CurrentTrackDuration</relatedStateVariable></argument>
      <argument><name>TrackMetaData</name><direction>out</direction><relatedStateVariable>CurrentTrackMetaData</relatedStateVariable></argument>
      <argument><name>TrackURI</name><direction>out</direction><relatedStateVariable>CurrentTrackURI</relatedStateVariable></argument>
      <argument><name>RelTime</name><direction>out</direction><relatedStateVariable>RelativeTimePosition</relatedStateVariable></argument>
      <argument><name>AbsTime</name><direction>out</direction><relatedStateVariable>AbsoluteTimePosition</relatedStateVariable></argument>
      <argument><name>RelCount</name><direction>out</direction><relatedStateVariable>RelativeCounterPosition</relatedStateVariable></argument>
      <argument><name>AbsCount</name><direction>out</direction><relatedStateVariable>AbsoluteCounterPosition</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetMediaInfo</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>NrTracks</name><direction>out</direction><relatedStateVariable>NumberOfTracks</relatedStateVariable></argument>
      <argument><name>MediaDuration</name><direction>out</direction><relatedStateVariable>CurrentMediaDuration</relatedStateVariable></argument>
      <argument><name>CurrentURI</name><direction>out</direction><relatedStateVariable>AVTransportURI</relatedStateVariable></argument>
      <argument><name>CurrentURIMetaData</name><direction>out</direction><relatedStateVariable>AVTransportURIMetaData</relatedStateVariable></argument>
      <argument><name>NextURI</name><direction>out</direction><relatedStateVariable>NextAVTransportURI</relatedStateVariable></argument>
      <argument><name>NextURIMetaData</name><direction>out</direction><relatedStateVariable>NextAVTransportURIMetaData</relatedStateVariable></argument>
      <argument><name>PlayMedium</name><direction>out</direction><relatedStateVariable>PlaybackStorageMedium</relatedStateVariable></argument>
      <argument><name>RecordMedium</name><direction>out</direction><relatedStateVariable>RecordStorageMedium</relatedStateVariable></argument>
      <argument><name>WriteStatus</name><direction>out</direction><relatedStateVariable>RecordMediumWriteStatus</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetTransportSettings</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>PlayMode</name><direction>out</direction><relatedStateVariable>CurrentPlayMode</relatedStateVariable></argument>
      <argument><name>RecQualityMode</name><direction>out</direction><relatedStateVariable>CurrentRecordQualityMode</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetCurrentTransportActions</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Actions</name><direction>out</direction><relatedStateVariable>CurrentTransportActions</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetDeviceCapabilities</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>PlayMedia</name><direction>out</direction><relatedStateVariable>PossiblePlaybackStorageMedia</relatedStateVariable></argument>
      <argument><name>RecMedia</name><direction>out</direction><relatedStateVariable>PossibleRecordStorageMedia</relatedStateVariable></argument>
      <argument><name>RecQualityModes</name><direction>out</direction><relatedStateVariable>PossibleRecordQualityModes</relatedStateVariable></argument>
    </argumentList></action>
  </actionList>
  <serviceStateTable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_InstanceID</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AVTransportURI</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AVTransportURIMetaData</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>NextAVTransportURI</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>NextAVTransportURIMetaData</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>TransportPlaySpeed</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>TransportState</name><dataType>string</dataType><allowedValueList><allowedValue>STOPPED</allowedValue><allowedValue>PLAYING</allowedValue><allowedValue>PAUSED_PLAYBACK</allowedValue><allowedValue>TRANSITIONING</allowedValue><allowedValue>NO_MEDIA_PRESENT</allowedValue></allowedValueList></stateVariable>
    <stateVariable sendEvents="no"><name>TransportStatus</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrack</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrackDuration</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrackMetaData</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrackURI</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RelativeTimePosition</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AbsoluteTimePosition</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RelativeCounterPosition</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AbsoluteCounterPosition</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>NumberOfTracks</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentMediaDuration</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PlaybackStorageMedium</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RecordStorageMedium</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RecordMediumWriteStatus</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentPlayMode</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentRecordQualityMode</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTransportActions</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_SeekMode</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_SeekTarget</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PossiblePlaybackStorageMedia</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PossibleRecordStorageMedia</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PossibleRecordQualityModes</name><dataType>string</dataType></stateVariable>
  </serviceStateTable>
</scpd>
"""

RCS_SCPD = """<?xml version="1.0" encoding="utf-8"?>
<scpd xmlns="urn:schemas-upnp-org:service-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <actionList>
    <action><name>GetVolume</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
      <argument><name>CurrentVolume</name><direction>out</direction><relatedStateVariable>Volume</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>SetVolume</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
      <argument><name>DesiredVolume</name><direction>in</direction><relatedStateVariable>Volume</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetMute</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
      <argument><name>CurrentMute</name><direction>out</direction><relatedStateVariable>Mute</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>SetMute</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
      <argument><name>DesiredMute</name><direction>in</direction><relatedStateVariable>Mute</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>ListPresets</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>CurrentPresetNameList</name><direction>out</direction><relatedStateVariable>PresetNameList</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>SelectPreset</name><argumentList>
      <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      <argument><name>PresetName</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_PresetName</relatedStateVariable></argument>
    </argumentList></action>
  </actionList>
  <serviceStateTable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_InstanceID</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_Channel</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_PresetName</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>Volume</name><dataType>ui2</dataType><allowedValueRange><minimum>0</minimum><maximum>100</maximum><step>1</step></allowedValueRange></stateVariable>
    <stateVariable sendEvents="yes"><name>Mute</name><dataType>boolean</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PresetNameList</name><dataType>string</dataType></stateVariable>
  </serviceStateTable>
</scpd>
"""

CMS_SCPD = """<?xml version="1.0" encoding="utf-8"?>
<scpd xmlns="urn:schemas-upnp-org:service-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <actionList>
    <action><name>GetProtocolInfo</name><argumentList>
      <argument><name>Source</name><direction>out</direction><relatedStateVariable>SourceProtocolInfo</relatedStateVariable></argument>
      <argument><name>Sink</name><direction>out</direction><relatedStateVariable>SinkProtocolInfo</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetCurrentConnectionIDs</name><argumentList>
      <argument><name>ConnectionIDs</name><direction>out</direction><relatedStateVariable>CurrentConnectionIDs</relatedStateVariable></argument>
    </argumentList></action>
    <action><name>GetCurrentConnectionInfo</name><argumentList>
      <argument><name>ConnectionID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_ConnectionID</relatedStateVariable></argument>
      <argument><name>RcsID</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_RcsID</relatedStateVariable></argument>
      <argument><name>AVTransportID</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_AVTransportID</relatedStateVariable></argument>
      <argument><name>ProtocolInfo</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ProtocolInfo</relatedStateVariable></argument>
      <argument><name>PeerConnectionManager</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ConnectionManager</relatedStateVariable></argument>
      <argument><name>PeerConnectionID</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ConnectionID</relatedStateVariable></argument>
      <argument><name>Direction</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_Direction</relatedStateVariable></argument>
      <argument><name>Status</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ConnectionStatus</relatedStateVariable></argument>
    </argumentList></action>
  </actionList>
  <serviceStateTable>
    <stateVariable sendEvents="no"><name>SourceProtocolInfo</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>SinkProtocolInfo</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentConnectionIDs</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ConnectionStatus</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ConnectionManager</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_Direction</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ProtocolInfo</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ConnectionID</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_AVTransportID</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_RcsID</name><dataType>i4</dataType></stateVariable>
  </serviceStateTable>
</scpd>
"""


def didl_value(meta, tag):
    m = re.search(r"<%s[^>]*>(.*?)</%s>" % (tag, tag), meta or "", re.S)
    return m.group(1).strip() if m else ""


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def ipv4_interfaces():
    """解析 ifconfig，得到 (ip, network) 列表（去掉回环和链路本地）"""
    out = []
    try:
        text = subprocess.run(["/sbin/ifconfig"], capture_output=True, text=True, timeout=5).stdout
    except Exception:
        return out
    for m in re.finditer(r"^\s+inet (\d+\.\d+\.\d+\.\d+) netmask (0x[0-9a-fA-F]+)", text, re.M):
        try:
            ip = ipaddress.IPv4Address(m.group(1))
        except ValueError:
            continue
        if ip.is_loopback or ip.is_link_local:
            continue
        prefix = bin(int(m.group(2), 16)).count("1")
        try:
            net = ipaddress.IPv4Network("%s/%d" % (ip, prefix), strict=False)
        except ValueError:
            continue
        if (str(ip), net) not in out:
            out.append((str(ip), net))
    return out


def guess_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("223.5.5.5", 80))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def mac_notify(text):
    """弹一条 macOS 通知，失败就算了"""
    try:
        safe = str(text).replace('"', "'").replace("\\", "")[:80]
        subprocess.run(
            ["osascript", "-e", 'display notification "%s" with title "TuneLink"' % safe],
            timeout=3, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass


def now_iso():
    return time.strftime("%a, %d %b %Y %H:%M:%S GMT", time.gmtime())


def ddhhmmss(sec):
    sec = max(0, int(sec))
    return "%02d:%02d:%02d" % (sec // 3600, (sec % 3600) // 60, sec % 60)


def parse_time(text):
    """'00:01:23' 或 '1:23' -> 秒"""
    parts = [int(x) for x in re.findall(r"\d+", text or "")]
    if not parts:
        return None
    if len(parts) == 1:
        return parts[0]
    if len(parts) == 2:
        return parts[0] * 60 + parts[1]
    return parts[0] * 3600 + parts[1] * 60 + parts[2]


class Engine:
    def __init__(self, name, notify=True):
        self.name = name
        self.lock = threading.RLock()
        self.proc = None
        self.uri = None
        self.meta = ""
        self.state = "STOPPED"
        self.started = 0.0
        self.paused_pos = 0.0
        self.duration = 0.0
        self.stalled = False
        self.play_mode = "NORMAL"
        self.force_ffplay = False
        self.ended = False
        self.ipc_path = ""
        self.disconnected = False
        self.next_uri = ""
        self.next_meta = ""
        self.history = []
        self.volume = 85
        self.muted = False
        self.notify_enabled = notify
        self.last_err = ""
        self.subs = []  # list of dict(service, callback, sid, seq)

    # ---------- 播放控制 ----------
    def _mpv_cmd(self, command, timeout=1.5):
        if not self.ipc_path:
            return None
        for _ in range(5):
            sock = None
            try:
                sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                sock.settimeout(timeout)
                sock.connect(self.ipc_path)
                sock.sendall((json.dumps({"command": command}) + "\n").encode("utf-8"))
                if command[0] != "get_property":
                    return True
                data = b""
                while b"\n" not in data:
                    chunk = sock.recv(65536)
                    if not chunk:
                        break
                    data += chunk
                line = data.decode("utf-8", "ignore").splitlines()[0]
                return json.loads(line).get("data")
            except Exception:
                time.sleep(0.12)
            finally:
                if sock is not None:
                    try:
                        sock.close()
                    except Exception:
                        pass
        return None

    def _kill(self):
        p = self.proc
        ipc = self.ipc_path
        if p and p.poll() is None and MPV and ipc:
            self._mpv_cmd(["quit"], timeout=0.5)
        self.proc = None
        self.ipc_path = ""
        if ipc:
            try:
                os.unlink(ipc)
            except OSError:
                pass
        if p and p.poll() is None:
            try:
                p.terminate()
                p.wait(timeout=2)
            except Exception:
                try:
                    p.kill()
                except Exception:
                    pass

    def _switch_next(self, uri, meta):
        with self.lock:
            if self.uri:
                self.history.append((self.uri, self.meta))
                self.history = self.history[-30:]
            self._kill()
            self.uri = uri
            self.meta = meta or ""
            self.duration = 0.0
            self.stalled = False
            self.paused_pos = 0.0
            self.state = "PLAYING"
            self.started = time.time()
        self._spawn(0.0)
        self.notify_state()
        # 手机投播代理通常只允许一个连接，ffprobe 再开一路会把 mpv 饿死
        if not uri.lower().startswith(("http://", "https://")):
            threading.Thread(target=self._probe_duration, args=(uri,), daemon=True).start()

    def _end_watch(self, p, uri):
        try:
            p.wait()
        except Exception:
            pass
        time.sleep(0.15)
        with self.lock:
            if self.proc is not p or self.uri != uri:
                return
        # 给手机一点时间下发下一首
        with self.lock:
            self.ended = True
        nxt, meta = "", ""
        for _ in range(15):
            with self.lock:
                if self.uri != uri:
                    self.ended = False
                    return
                nxt, meta = self.next_uri, self.next_meta
            if nxt:
                break
            time.sleep(0.1)
        with self.lock:
            if self.proc is not p or self.uri != uri:
                return
            self.proc = None
            self.ipc_path = ""
            log("结束检查 mode=%s nxt=%r uri=%r" % (self.play_mode, self.next_uri, self.uri))
            if not nxt and self.play_mode in ("REPEAT_ONE", "REPEAT_ALL") and self.uri:
                nxt, meta = self.uri, self.meta
            self.ended = False
            if not nxt:
                self.state = "STOPPED"
                self.paused_pos = 0.0
            else:
                self.next_uri = ""
                self.next_meta = ""
        if nxt:
            log("自动播放下一首:", nxt[:80])
            self._switch_next(nxt, meta)
        else:
            self.notify_state()
            log("播放结束")

    def _read_stderr(self, p):
        try:
            for line in iter(p.stderr.readline, b""):
                text = line.decode("utf-8", "ignore").strip()
                if text:
                    self.last_err = text[-300:]
        except Exception:
            pass

    def stop(self):
        with self.lock:
            self._kill()
            self.state = "STOPPED"
            self.paused_pos = 0.0
        self.notify_state()
        log("停止")

    def set_uri(self, uri, meta="", record=True):
        with self.lock:
            if record and self.uri:
                self.history.append((self.uri, self.meta))
                self.history = self.history[-30:]
            self._kill()
            self.uri = uri
            self.meta = meta or ""
            self.state = "STOPPED"
            self.paused_pos = 0.0
            self.duration = 0.0
            self.stalled = False
        log("收到投播地址:", uri)
        title = self._meta_title()
        if title:
            log("曲目:", title)
        if self.notify_enabled:
            mac_notify("正在播放：" + title if title else "收到投播")
        self.notify_state()
        threading.Thread(target=self._probe_duration, args=(uri,), daemon=True).start()

    def disconnect(self):
        with self.lock:
            self._kill()
            self.state = "STOPPED"
            self.paused_pos = 0.0
            self.disconnected = True
        self.notify_state()
        log("已断开投播（手机可以继续用扬声器）")

    def reconnect(self):
        with self.lock:
            self.disconnected = False
        log("已恢复可投播")

    def set_next(self, uri, meta=""):
        with self.lock:
            self.next_uri = uri or ""
            self.next_meta = meta or ""
        log("下一首已登记:", didl_value(self.next_meta, "dc:title") or self.next_uri)

    def play_next(self):
        with self.lock:
            uri, meta = self.next_uri, self.next_meta
            self.next_uri = ""
            self.next_meta = ""
        if not uri:
            log("没有下一首")
            return False
        self.set_uri(uri, meta)
        self.play()
        return True

    def play_previous(self):
        with self.lock:
            if not self.history:
                log("没有上一首")
                return False
            uri, meta = self.history.pop()
        self.set_uri(uri, meta, record=False)
        self.play()
        return True

    def _meta_album(self):
        m = re.search(r"<upnp:album>(.*?)</upnp:album>", self.meta, re.S)
        return m.group(1).strip() if m else ""

    def _meta_artist(self):
        for pat in (r"<upnp:artist>(.*?)</upnp:artist>",
                    r"<dc:creator>(.*?)</dc:creator>",
                    r"<artist>(.*?)</artist>"):
            m = re.search(pat, self.meta, re.S)
            if m:
                return m.group(1).strip()
        return ""

    def _meta_art(self):
        m = re.search(r"<upnp:albumArtURI[^>]*>(.*?)</upnp:albumArtURI>", self.meta, re.S)
        if m:
            return m.group(1).strip()
        m = re.search(r'albumArtURI="([^"]+)"', self.meta)
        return m.group(1).strip() if m else ""

    def _meta_title(self):
        try:
            m = re.search(r"<dc:title>(.*?)</dc:title>", self.meta, re.S)
            return m.group(1).strip() if m else ""
        except Exception:
            return ""

    def _probe_duration(self, uri):
        try:
            out = subprocess.run(
                [FFPROBE, "-v", "error", "-show_entries", "format=duration",
                 "-of", "csv=p=0", uri],
                capture_output=True, text=True, timeout=8)
            d = float((out.stdout or "").strip())
        except Exception:
            return
        with self.lock:
            if self.uri == uri and d > 0:
                self.duration = d

    def _spawn(self, offset=0.0, watch=True):
        if not self.uri:
            return
        vol = 0 if self.muted else int(round(self._gain()))
        if MPV and not self.force_ffplay:
            self.ipc_path = "/tmp/dsh-mpv-%d-%d.sock" % (os.getpid(), int(time.time() * 1000))
            try:
                os.unlink(self.ipc_path)
            except OSError:
                pass
            cmd = [MPV, "--no-video", "--no-terminal", "--really-quiet",
                   "--demuxer-max-bytes=32MiB",
                   "--demuxer-max-back-bytes=8MiB", "--audio-buffer=0.5",
                   "--cache=yes", "--cache-secs=120", "--demuxer-readahead-secs=60",
                   "--network-timeout=30",
                   "--input-ipc-server=" + self.ipc_path,
                   "--volume=%d" % vol]
            if self.muted:
                cmd.append("--mute=yes")
            if offset > 0:
                cmd.append("--start=%.1f" % offset)
            cmd.append(self.uri)
        else:
            cmd = [FFPLAY, "-nodisp", "-autoexit", "-loglevel", "quiet",
                   "-volume", str(vol), "-ss", "%.1f" % offset, self.uri]
        self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        self.last_err = ""
        threading.Thread(target=self._read_stderr, args=(self.proc,), daemon=True).start()
        threading.Thread(target=self._end_watch, args=(self.proc, self.uri), daemon=True).start()
        self.started = time.time() - offset
        self.state = "PLAYING"
        if MPV and watch:
            threading.Thread(target=self._mpv_watch, args=(self.uri,), daemon=True).start()

    def _mpv_watch(self, uri):
        miss = 0
        retries = 0
        last_pos = 0.0
        while True:
            time.sleep(1.0)
            if self.uri != uri:
                return
            p = self.proc
            if p is None or p.poll() is not None:
                return
            pos = self._mpv_cmd(["get_property", "time-pos"])
            if isinstance(pos, (int, float)):
                miss = 0
                last_pos = float(pos)
                if self.duration <= 0:
                    d = self._mpv_cmd(["get_property", "duration"])
                    if isinstance(d, (int, float)) and d > 0:
                        self.duration = float(d)
                continue
            miss += 1
            if miss < 5:
                continue
            if retries >= 1:
                log("mpv 多次无法起播，暂停")
                with self.lock:
                    self.state = "PAUSED_PLAYBACK"
                    self.stalled = True
                    self.paused_pos = last_pos
                    self._kill()
                self.notify_state()
                return
            retries += 1
            miss = 0
            with self.lock:
                if self.uri != uri:
                    return
                err = self.last_err[:200]
            log("mpv 无响应，重开第 %d 次，错误: %s" % (retries, err))
            with self.lock:
                if self.uri != uri:
                    return
                if retries >= 1 and MPV:
                    self.force_ffplay = True
                    log("改用 ffplay 重试")
                self._kill()
                self._spawn(0.0, watch=False)

    def play(self):
        with self.lock:
            p = self.proc
            if self.state == "PLAYING" and p and p.poll() is None:
                pass  # 已经在播，别从头重来
            elif self.state == "PAUSED_PLAYBACK" and p and p.poll() is None:
                if MPV:
                    self._mpv_cmd(["set_property", "pause", False])
                else:
                    try:
                        p.send_signal(18)  # SIGCONT
                    except Exception:
                        pass
                self.started = time.time() - self.paused_pos
                self.state = "PLAYING"
            elif self.uri:
                self._spawn(self.paused_pos if self.state == "PAUSED_PLAYBACK" else 0.0)
        self.notify_state()
        log("播放")

    def pause(self):
        with self.lock:
            if self.proc and self.proc.poll() is None and self.state == "PLAYING":
                self.paused_pos = self.position()
                if MPV:
                    self._mpv_cmd(["set_property", "pause", True])
                else:
                    try:
                        self.proc.send_signal(19)  # SIGSTOP
                    except Exception:
                        pass
                self.state = "PAUSED_PLAYBACK"
        self.notify_state()
        log("暂停")

    def seek(self, target):
        pos = parse_time(target)
        if pos is None:
            return False
        log("执行 Seek ->", target, "模式", self.state)
        with self.lock:
            was_paused = self.state == "PAUSED_PLAYBACK"
            if MPV and self.proc and self.proc.poll() is None:
                self._mpv_cmd(["seek", pos, "absolute"])
                if was_paused:
                    self.paused_pos = pos
                else:
                    self.started = time.time() - pos
            else:
                self._kill()
                self._spawn(pos)
                if was_paused:
                    self.paused_pos = pos
                    try:
                        self.proc.send_signal(19)  # SIGSTOP
                    except Exception:
                        pass
                    self.state = "PAUSED_PLAYBACK"
        self.notify_state()
        # 校验是否真的跳过去了（不可 seek 的流会原地不动）
        if MPV and self.proc and self.proc.poll() is None:
            time.sleep(0.35)
            cur = self._mpv_cmd(["get_property", "time-pos"])
            if isinstance(cur, (int, float)) and abs(float(cur) - pos) > 3.0:
                log("跳转未生效：目标 %.1f 实际 %.1f" % (pos, float(cur)))
                return False
        log("跳转到", ddhhmmss(pos))
        return True

    def seek_seconds(self, pos, relative=False):
        if relative:
            pos = self.position() + pos
        pos = max(0.0, float(pos))
        self.seek(ddhhmmss(pos))

    def position(self):
        if self.ended and self.duration > 0:
            return self.duration
        if MPV and self.proc and self.state in ("PLAYING", "PAUSED_PLAYBACK"):
            v = self._mpv_cmd(["get_property", "time-pos"])
            if isinstance(v, (int, float)):
                return max(0.0, float(v))
        if self.state == "PLAYING":
            return max(0.0, time.time() - self.started)
        if self.state == "PAUSED_PLAYBACK":
            return self.paused_pos
        return 0.0

    def _gain(self):
        # UI 0-100 映射到播放器增益：开方曲线，低音量段更平缓，只有 0 才真正无声
        v = max(0.0, min(100.0, float(self.volume)))
        return max(0.0, min(100.0, 100.0 * (v / 100.0) ** 0.5))

    def set_volume(self, v):
        with self.lock:
            self.volume = max(0.0, min(100.0, float(v)))
            g = self._gain()
            if self.proc and self.proc.poll() is None and self.state == "PLAYING":
                if MPV:
                    self._mpv_cmd(["set_property", "volume", g])
                else:
                    pos = self.position()
                    self._kill()
                    self._spawn(pos)
        log("音量:", round(self.volume, 1))
        self.notify_volume()

    def set_mute(self, muted):
        with self.lock:
            self.muted = bool(muted)
            if self.proc and self.proc.poll() is None and self.state == "PLAYING":
                if MPV:
                    self._mpv_cmd(["set_property", "mute", self.muted])
                else:
                    pos = self.position()
                    self._kill()
                    self._spawn(pos)
        self.notify_volume()

    # ---------- 事件 ----------
    def add_sub(self, service, callback):
        sid = "uuid:" + str(uuid.uuid4())
        self.subs.append({"service": service, "callback": callback, "sid": sid, "seq": 0})
        return sid

    def drop_sub(self, sid):
        self.subs = [s for s in self.subs if s["sid"] != sid]

    def _send_event(self, sub, body):
        try:
            req = urllib.request.Request(
                sub["callback"],
                data=body.encode("utf-8"),
                headers={
                    "Content-Type": 'text/xml; charset="utf-8"',
                    "NT": "upnp:event",
                    "NTS": "upnp:propchange",
                    "SID": sub["sid"],
                    "SEQ": str(sub["seq"]),
                },
                method="NOTIFY",
            )
            sub["seq"] += 1
            urllib.request.urlopen(req, timeout=2).read()
        except Exception:
            pass

    @staticmethod
    def _avt_body(state):
        return ('<?xml version="1.0"?><e:propertyset xmlns:e="urn:schemas-upnp-org:event-1-0">'
                '<e:property><LastChange><Event xmlns="urn:schemas-upnp-org:metadata-1-0/AVT/">'
                '<InstanceID val="0"><TransportState val="%s"/></InstanceID></Event>'
                '</LastChange></e:property></e:propertyset>' % state)

    def _rcs_body(self):
        return ('<?xml version="1.0"?><e:propertyset xmlns:e="urn:schemas-upnp-org:event-1-0">'
                '<e:property><LastChange><Event xmlns="urn:schemas-upnp-org:metadata-1-0/RCS/">'
                '<InstanceID val="0"><Volume channel="Master" val="%d"/></InstanceID></Event>'
                '</LastChange></e:property></e:propertyset>' % self.volume)

    def notify_state(self):
        body = self._avt_body(self.state)
        for s in list(self.subs):
            if s["service"] == AVT:
                self._send_event(s, body)

    def notify_volume(self):
        body = self._rcs_body()
        for s in list(self.subs):
            if s["service"] == RCS:
                self._send_event(s, body)

    def send_initial(self, sid, service):
        for s in list(self.subs):
            if s["sid"] != sid:
                continue
            if service == AVT:
                self._send_event(s, self._avt_body(self.state))
            elif service == RCS:
                self._send_event(s, self._rcs_body())


def build_soap_response(service, action, args):
    inner = "".join("<%s>%s</%s>" % (k, v, k) for k, v in args.items())
    return ('<?xml version="1.0"?>'
            '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
            's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
            '<s:Body><u:%sResponse xmlns:u="%s">%s</u:%sResponse></s:Body></s:Envelope>'
            % (action, service, inner, action))


def build_soap_fault(code=501, desc="Action Failed"):
    return ('<?xml version="1.0"?>'
            '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
            's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
            '<s:Body><s:Fault><faultcode>s:Client</faultcode>'
            '<faultstring>UPnPError</faultstring><detail>'
            '<UPnPError xmlns="urn:schemas-upnp-org:control-1-0">'
            '<errorCode>%d</errorCode><errorDescription>%s</errorDescription>'
            '</UPnPError></detail></s:Fault></s:Body></s:Envelope>' % (code, desc))


def parse_soap(body):
    """返回 (action, dict(args))"""
    root = ET.fromstring(body)
    body_el = root.find("{http://schemas.xmlsoap.org/soap/envelope/}Body")
    if body_el is None:
        return None, {}
    action_el = list(body_el)[0]
    action = action_el.tag.split("}")[-1]
    args = {}
    for child in list(action_el):
        args[child.tag.split("}")[-1]] = child.text or ""
    return action, args


class Handler(BaseHTTPRequestHandler):
    server_version = "DSHMediaRenderer/1.0"
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def _xml(self, text, code=200):
        data = text.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", 'text/xml; charset="utf-8"')
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _ok(self):
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def _send(self, data, ctype="text/plain; charset=utf-8", code=200):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if data:
            self.wfile.write(data)

    def _json(self, obj):
        self._send(json.dumps(obj, ensure_ascii=False).encode("utf-8"),
                   "application/json; charset=utf-8")

    def _html(self, text):
        self._send(text.encode("utf-8"), "text/html; charset=utf-8")

    def do_GET(self):
        srv = self.server
        path = self.path.split("?")[0]
        if srv.engine.disconnected and path in ("/device.xml", "/AVTransport.xml",
                                                "/RenderingControl.xml", "/ConnectionManager.xml"):
            return self._send(b"disconnected", "text/plain; charset=utf-8", 503)
        if path == "/device.xml":
            return self._xml(srv.device_xml)
        if path == "/AVTransport.xml":
            return self._xml(AVT_SCPD)
        if path == "/RenderingControl.xml":
            return self._xml(RCS_SCPD)
        if path == "/ConnectionManager.xml":
            return self._xml(CMS_SCPD)
        if path not in ("/status", "/favicon.ico"):
            log("HTTP GET", path, "from", self.client_address[0])
        if path == "/queue":
            e = srv.engine
            def item(uri, meta):
                return {"title": didl_value(meta, "dc:title") or uri,
                        "artist": didl_value(meta, "upnp:artist"),
                        "uri": uri or ""}
            return self._json({
                "current": item(e.uri or "", e.meta) if e.uri else None,
                "next": item(e.next_uri, e.next_meta) if e.next_uri else None,
                "history": [item(u, m) for u, m in reversed(e.history[-20:])],
            })
        if path == "/status":
            e = srv.engine
            return self._json({
                "name": e.name,
                "state": e.state,
                "title": e._meta_title(),
                "artist": e._meta_artist(),
                "album": e._meta_album(),
                "art": e._meta_art(),
                "uri": e.uri or "",
                "stalled": bool(getattr(e, "stalled", False)),
                "position": round(e.position(), 1),
                "duration": round(e.duration, 1),
                "volume": e.volume,
                "muted": e.muted,
                "connected": not e.disconnected,
                "can_prev": bool(e.history),
                "can_next": bool(e.next_uri),
                "next_title": didl_value(e.next_meta, "dc:title") or (e.next_uri or ""),
            })
        if path == "/favicon.ico":
            return self._send(b"", "image/x-icon", 204)
        return self._send("TuneLink".encode("utf-8"), "text/plain; charset=utf-8")

    def do_SUBSCRIBE(self):
        srv = self.server
        base = self.path.split("?")[0]
        service = None
        for svc, url in ((AVT, "/AVTransport/event"), (RCS, "/RenderingControl/event"), (CMS, "/ConnectionManager/event")):
            if base == url:
                service = svc
        if not service:
            return self._ok()
        cb = self.headers.get("CALLBACK", "")
        m = re.search(r"<([^>]+)>", cb)
        callback = m.group(1) if m else ""
        if callback:
            sid = srv.engine.add_sub(service, callback)
            threading.Thread(target=srv.engine.send_initial, args=(sid, service), daemon=True).start()
        else:
            sid = "uuid:" + str(uuid.uuid4())
        self.send_response(200)
        self.send_header("SID", sid)
        self.send_header("TIMEOUT", "Second-1800")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_UNSUBSCRIBE(self):
        srv = self.server
        sid = self.headers.get("SID", "")
        srv.engine.drop_sub(sid)
        self._ok()

    def do_POST(self):
        srv = self.server
        if self.path.split("?")[0] != "/control":
            if srv.engine.disconnected:
                return self._send(b"disconnected", "text/plain; charset=utf-8", 503)
            act_log = self.headers.get("SOAPACTION", "").strip('"').split("#")[-1]
            if act_log not in ("GetPositionInfo", "GetTransportInfo", "GetVolume",
                               "GetMediaInfo", "GetTransportSettings",
                               "GetCurrentTransportActions", "GetDeviceCapabilities",
                               "GetMute", "GetVolume"):
                log("SOAP", act_log, "from", self.client_address[0])
        if self.path.split("?")[0] == "/control":
            return self._control()
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length)
        soapaction = self.headers.get("SOAPACTION", "").strip('"')
        action = soapaction.split("#")[-1]
        try:
            _, args = parse_soap(body)
        except Exception:
            return self._xml(build_soap_fault(402), 500)
        if not action:
            action = ""
        try:
            xml = self.handle_action(action, args)
        except Exception as e:
            log("动作出错", action, e)
            return self._xml(build_soap_fault(501), 500)
        if xml is None:
            return self._xml(build_soap_fault(401, "Invalid Action"), 500)
        return self._xml(xml)

    def _control(self):
        e = self.server.engine
        length = int(self.headers.get("Content-Length") or 0)
        try:
            data = json.loads(self.rfile.read(length) or b"{}")
        except Exception:
            data = {}
        action = str(data.get("action", ""))
        value = data.get("value")
        try:
            if action == "play":
                e.play()
            elif action == "pause":
                e.pause()
            elif action == "stop":
                e.stop()
            elif action == "seek":
                e.seek_seconds(float(value or 0), relative=bool(data.get("relative")))
            elif action == "volume":
                e.set_volume(float(value or 0))
            elif action == "disconnect":
                e.disconnect()
            elif action == "reconnect":
                e.reconnect()
            elif action == "next":
                e.play_next()
            elif action == "prev":
                e.play_previous()
            elif action == "mute":
                e.set_mute(not e.muted)
            else:
                return self._json({"ok": False, "error": "unknown action"})
        except Exception as ex:
            return self._json({"ok": False, "error": str(ex)})
        return self._json({"ok": True, "state": e.state})

    def handle_action(self, action, a):
        e = self.server.engine
        if action == "SetAVTransportURI":
            e.set_uri(a.get("CurrentURI", ""), a.get("CurrentURIMetaData", ""))
            return build_soap_response(AVT, action, {})
        if action == "SetNextAVTransportURI":
            e.set_next(a.get("NextURI", ""), a.get("NextURIMetaData", ""))
            return build_soap_response(AVT, action, {})
        if action == "Play":
            e.play()
            return build_soap_response(AVT, action, {})
        if action == "Pause":
            e.pause()
            return build_soap_response(AVT, action, {})
        if action == "Stop":
            e.stop()
            return build_soap_response(AVT, action, {})
        if action == "Seek":
            log("Seek 参数:", a)
            target = a.get("Target") or a.get("DesiredTime") or a.get("SeekTarget") or ""
            if not e.seek(target):
                return build_soap_fault(701, "Transition not available")
            return build_soap_response(AVT, action, {})
        if action == "Next":
            e.play_next()
            return build_soap_response(AVT, action, {})
        if action == "Previous":
            e.play_previous()
            return build_soap_response(AVT, action, {})
        if action == "GetTransportInfo":
            return build_soap_response(AVT, action, {
                "CurrentTransportState": e.state,
                "CurrentTransportStatus": "OK",
                "CurrentSpeed": "1",
            })
        if action == "GetPositionInfo":
            t = e.position()
            return build_soap_response(AVT, action, {
                "Track": "1",
                "TrackDuration": ddhhmmss(e.duration),
                "TrackMetaData": e.meta,
                "TrackURI": e.uri or "",
                "RelTime": ddhhmmss(t),
                "AbsTime": ddhhmmss(t),
                "RelCount": "2147483647",
                "AbsCount": "2147483647",
            })
        if action == "GetMediaInfo":
            return build_soap_response(AVT, action, {
                "NrTracks": "1",
                "MediaDuration": ddhhmmss(e.duration),
                "CurrentURI": e.uri or "",
                "CurrentURIMetaData": e.meta,
                "NextURI": e.next_uri or "",
                "NextURIMetaData": e.next_meta or "",
                "PlayMedium": "NETWORK",
                "RecordMedium": "NOT_IMPLEMENTED",
                "WriteStatus": "NOT_IMPLEMENTED",
            })
        if action == "SetPlayMode":
            mode = a.get("NewPlayMode", "NORMAL")
            if mode in ("NORMAL", "REPEAT_ONE", "REPEAT_ALL", "SHUFFLE"):
                e.play_mode = mode
            return build_soap_response(AVT, action, {})
        if action == "GetTransportSettings":
            return build_soap_response(AVT, action, {
                "PlayMode": e.play_mode,
                "RecQualityMode": "NOT_IMPLEMENTED",
            })
        if action == "GetCurrentTransportActions":
            return build_soap_response(AVT, action, {
                "Actions": "Play,Stop,Pause,Seek,Next,Previous",
            })
        if action == "GetDeviceCapabilities":
            return build_soap_response(AVT, action, {
                "PlayMedia": "NETWORK",
                "RecMedia": "NOT_IMPLEMENTED",
                "RecQualityModes": "NOT_IMPLEMENTED",
            })
        if action == "GetVolume":
            return build_soap_response(RCS, action, {"CurrentVolume": str(e.volume)})
        if action == "SetVolume":
            try:
                e.set_volume(int(a.get("DesiredVolume", "85")))
            except Exception:
                pass
            return build_soap_response(RCS, action, {})
        if action == "GetMute":
            return build_soap_response(RCS, action, {"CurrentMute": "1" if e.muted else "0"})
        if action == "SetMute":
            e.set_mute(a.get("DesiredMute", "0") in ("1", "true", "True"))
            return build_soap_response(RCS, action, {})
        if action == "ListPresets":
            return build_soap_response(RCS, action, {"CurrentPresetNameList": "FactoryDefaults"})
        if action == "SelectPreset":
            return build_soap_response(RCS, action, {})
        if action == "GetProtocolInfo":
            return build_soap_response(CMS, action, {
                "Source": "",
                "Sink": SINK_PROTOCOL_INFO,
            })
        if action == "GetCurrentConnectionIDs":
            return build_soap_response(CMS, action, {"ConnectionIDs": "0"})
        if action == "GetCurrentConnectionInfo":
            return build_soap_response(CMS, action, {
                "RcsID": "0", "AVTransportID": "0", "ProtocolInfo": "",
                "PeerConnectionManager": "", "PeerConnectionID": "-1",
                "Direction": "Input", "Status": "OK",
            })
        return None


class Ssdp(threading.Thread):
    def __init__(self, ifaces, port, udn, engine):
        super().__init__(daemon=True)
        self.engine = engine
        self.ifaces = ifaces or [("127.0.0.1", ipaddress.IPv4Network("127.0.0.0/8"))]
        self.port = port
        self.udn = udn
        self.stop_flag = False

    def location(self, ip):
        return "http://%s:%d/device.xml" % (ip, self.port)

    def ip_for(self, remote):
        try:
            r = ipaddress.IPv4Address(remote)
        except ValueError:
            return self.ifaces[0][0]
        for ip, net in self.ifaces:
            if r in net:
                return ip
        return self.ifaces[0][0]

    def _targets(self):
        return [
            ("upnp:rootdevice", self.udn + "::upnp:rootdevice"),
            ("uuid:" + self.udn[5:], self.udn),
            (DEVICE_TYPE, self.udn + "::" + DEVICE_TYPE),
            (AVT, self.udn + "::" + AVT),
            (RCS, self.udn + "::" + RCS),
            (CMS, self.udn + "::" + CMS),
        ]

    def respond(self, sock, addr, st, usn):
        ip = self.ip_for(addr[0])
        msg = ("HTTP/1.1 200 OK\r\n"
               "CACHE-CONTROL: max-age=1800\r\n"
               "DATE: %s\r\n"
               "EXT:\r\n"
               "LOCATION: %s\r\n"
               "SERVER: Darwin/UpnP/1.0 DSHMediaRenderer/1.0\r\n"
               "ST: %s\r\n"
               "USN: %s\r\n"
               "Content-Length: 0\r\n\r\n" % (now_iso(), self.location(ip), st, usn))
        try:
            sock.sendto(msg.encode("utf-8"), addr)
        except Exception as e:
            log("SSDP 回应失败", e)

    def run(self):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            sock.bind(("", SSDP_PORT))
        except OSError as e:
            log("SSDP 端口 1900 绑定失败，关闭发现功能：%s" % e)
            sock.close()
            return
        joined = 0
        for ip, net in self.ifaces:
            try:
                mreq = struct.pack("4s4s", socket.inet_aton(SSDP_ADDR), socket.inet_aton(ip))
                sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, mreq)
                joined += 1
                log("SSDP 加入组播：%s (%s)" % (ip, net))
            except OSError as e:
                log("SSDP 组播加入失败 %s: %s" % (ip, e))
        def watch_ifaces():
            while not self.stop_flag:
                time.sleep(20)
                new = ipv4_interfaces()
                if [str(n) for _, n in new] == [str(n) for _, n in self.ifaces]:
                    continue
                self.ifaces = new
                for ip, net in new:
                    try:
                        mreq = struct.pack("4s4s", socket.inet_aton(SSDP_ADDR), socket.inet_aton(ip))
                        sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, mreq)
                    except OSError:
                        pass
                log("网段变化，已更新：%s" % ", ".join("%s(%s)" % (i, n) for i, n in new))

        threading.Thread(target=watch_ifaces, daemon=True).start()

        sock.settimeout(1.0)
        last_notify = 0.0
        last_seen = {}
        while not self.stop_flag:
            try:
                data, addr = sock.recvfrom(4096)
            except socket.timeout:
                data, addr = None, None
            except OSError:
                break
            if data:
                text = data.decode("utf-8", "ignore")
                if text.startswith("M-SEARCH") and not self.engine.disconnected:
                    m = re.search(r"(?im)^ST:\s*(\S+)", text)
                    st = m.group(1) if m else "ssdp:all"
                    if "dial" not in st.lower():
                        key = (addr[0], st)
                        now = time.time()
                        if now - last_seen.get(key, 0) > 60:
                            last_seen[key] = now
                            log("发现请求来自", addr[0], "ST=", st)
                    for tst, usn in self._targets():
                        if st in ("ssdp:all", tst):
                            self.respond(sock, addr, tst, usn)
            if time.time() - last_notify > 300 and not self.engine.disconnected:
                last_notify = time.time()
                for ip, net in self.ifaces:
                    loc = self.location(ip)
                    for tst, usn in self._targets():
                        msg = ("NOTIFY * HTTP/1.1\r\n"
                               "HOST: %s:%d\r\n"
                               "CACHE-CONTROL: max-age=1800\r\n"
                               "LOCATION: %s\r\n"
                               "NT: %s\r\n"
                               "NTS: ssdp:alive\r\n"
                               "SERVER: Darwin/UpnP/1.0 DSHMediaRenderer/1.0\r\n"
                               "USN: %s\r\n"
                               "Content-Length: 0\r\n\r\n" % (SSDP_ADDR, SSDP_PORT, loc, tst, usn))
                        try:
                            sock.sendto(msg.encode("utf-8"), (SSDP_ADDR, SSDP_PORT))
                        except Exception:
                            pass
        sock.close()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--name", default="TuneLink")
    ap.add_argument("--port", type=int, default=47999)
    ap.add_argument("--ip", default=None, help="本机局域网 IP，默认自动探测")
    ap.add_argument("--no-notify", action="store_true", help="关掉投播时的系统通知")
    args = ap.parse_args()

    ifaces = ipv4_interfaces()
    ip = args.ip or (ifaces[0][0] if ifaces else guess_ip())
    udn = "uuid:" + str(uuid.uuid5(uuid.NAMESPACE_URL, "dsh-dlna-renderer-" + ip + ":" + str(args.port)))
    engine = Engine(args.name, notify=not args.no_notify)

    class Server(ThreadingHTTPServer):
        daemon_threads = True
        allow_reuse_address = True

    httpd = Server(("0.0.0.0", args.port), Handler)
    httpd.engine = engine
    httpd.device_xml = DEVICE_XML.format(
        device_type=DEVICE_TYPE, name=args.name, udn=udn,
        avt=AVT, avt_id=SERVICE_ID[AVT], rcs=RCS, rcs_id=SERVICE_ID[RCS],
        cms=CMS, cms_id=SERVICE_ID[CMS])

    ssdp = Ssdp(ifaces, args.port, udn, engine)
    ssdp.start()
    t = threading.Thread(target=httpd.serve_forever, daemon=True)
    t.start()
    log("播放器：%s" % (MPV or FFPLAY))
    log("设备已上线：%s" % args.name)
    log("描述：http://%s:%d/device.xml" % (ip, args.port))
    log("在同一 Wi-Fi 下，用华为音乐播放页的「多屏互动」找它")
    def _term(signum, frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, _term)
    signal.signal(signal.SIGINT, _term)

    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        pass
    finally:
        ssdp.stop_flag = True
        engine.stop()
        httpd.shutdown()


if __name__ == "__main__":
    main()
