# BDSL App API Integration

The Flutter app is wired to the FastAPI backend in:

```text
BDSL APP/Backend
```

## Backend Base URL

For Android Studio normal Run button, the app reads backend URL from:

```text
.env
```

Current value:

```text
BDSL_API_BASE=http://192.168.0.104:8000
```

If your PC IP changes, update only this `.env` value and run again from Android Studio.

The fallback app backend URL is:

```text
http://10.0.2.2:8000
```

This fallback is correct for the Android emulator when `.env` is missing.

Command-line override also works:

```powershell
flutter run --dart-define=BDSL_API_BASE=http://<PC_IP>:8000
```

For Windows/Desktop Flutter:

```powershell
flutter run -d windows --dart-define=BDSL_API_BASE=http://127.0.0.1:8000
```

## Integrated Features

- Sign to Text:
  - Uses camera preview.
  - Streams compressed frames to:
    `ws://<backend>/api/v1/ws/live`
  - Shows live Top-5 predictions and confidence.

- Text to Sign:
  - Calls:
    `GET /api/v1/signs/search?q=<word>`
  - Plays the returned static video URL.

- Speech to Sign:
  - Uses on-device speech recognition.
  - Sends recognized text to the same sign lookup endpoint.
  - Plays the matched sign video.

## Backend Must Be Running

```powershell
cd "D:\Thesis Work\BDSL Thesis\Nasima_Mam_4.1_#5\Datasets\BDSL102\BDSL APP\Backend"
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Check:

```text
http://127.0.0.1:8000/health
```
