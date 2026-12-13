# HLS strategy A validation spike (task 9.1)

Throwaway tooling for OpenSpec change `web-video-sniffer-and-downloads`. Not shipped with Cotton.

## Mac setup

```bash
brew install ffmpeg   # if needed
./mac/make-fixtures.sh --smoke-only   # or without flag for full ladder
python3 mac/server.py --port 8765
```

Verify from the Mac:

```bash
curl -sI -H "Range: bytes=0-1023" http://127.0.0.1:8765/smoke-ts/index.m3u8
```

## iPhone / Simulator (HLSSpike)

1. Open `HLSSpike/HLSSpike.xcodeproj` in Xcode.
2. Build for a simulator or your device (deployment target iOS 16).
3. **On a real iPhone:** use your Mac's LAN IP in the URL field, e.g. `http://192.168.1.42:8765/smoke-ts/index.m3u8` (not `127.0.0.1`).
4. Allow **Local Network** when iOS prompts on first load.
5. Tap **Run download + export**. Confirm `requests.log` on the Mac shows `HLSSpikeTestUA/1.0` and cookie `spike_session=fixture`.
6. After success, open **Files → On My iPhone → HLSSpike** for the exported `.mp4`.

Cookie-gated path for criterion 1: `http://<mac-ip>:8765/gate/cookie/smoke-ts/index.m3u8`

Paste the on-screen log into `openspec/changes/web-video-sniffer-and-downloads/spike-hls-strategy-a.md` Results (task 9.1.5 checkpoint).