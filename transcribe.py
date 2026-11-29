import io
import json
import os
import sys


def main():
    try:
        from faster_whisper import WhisperModel
        from faster_whisper.audio import decode_audio
    except ModuleNotFoundError as error:
        print(
            "Installiere die Transkriptionsabhängigkeiten in der Python-Umgebung "
            "mit python -m pip install -r requirements-transcription.txt. "
            f"Details: {error}",
            file=sys.stderr,
        )
        return 1

    try:
        audio = decode_audio(io.BytesIO(sys.stdin.buffer.read()))
    except Exception as error:
        print(f"Die Audiodatei konnte nicht gelesen werden. {error}", file=sys.stderr)
        return 1

    model_name = os.environ.get("STORYTIME_WHISPER_MODEL") or "base"
    try:
        model = WhisperModel(model_name, device="cpu", compute_type="int8")
        cues, _ = model.transcribe(audio, vad_filter=True)
        segments = [
            {"start": cue.start, "end": cue.end, "text": cue.text.strip()}
            for cue in cues
            if cue.text.strip()
        ]
    except Exception as error:
        print(
            f"Die Spracherkennung mit dem Modell {model_name} ist fehlgeschlagen. {error}",
            file=sys.stderr,
        )
        return 1

    print(json.dumps(segments))
    return 0


if __name__ == "__main__":
    sys.exit(main())
