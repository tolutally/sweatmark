"""Stitch clips + voiceover into a 9:16 video with burned-in captions, hook text and AI label."""
from __future__ import annotations

import json
import subprocess
from pathlib import Path


def duration(path: Path) -> float:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "json", str(path)],
                         check=True, capture_output=True, text=True).stdout
    return float(json.loads(out)["format"]["duration"])


def _ts(t: float) -> str:
    h, rem = divmod(max(t, 0), 3600)
    m, s = divmod(rem, 60)
    return f"{int(h)}:{int(m):02d}:{s:05.2f}"


def _esc(text: str) -> str:
    return text.replace("\\", "\\\\").replace("{", "(").replace("}", ")").replace("\n", " ")


def write_ass(words: list[tuple[str, float, float]], hook: str, label: str, dest: Path, w: int, h: int) -> Path:
    """Captions in 3-word chunks (TikTok style), hook for the first 2.5s, AI label for the whole video."""
    end_all = words[-1][2] if words else 3.0
    lines = [
        "[Script Info]", "ScriptType: v4.00+", f"PlayResX: {w}", f"PlayResY: {h}", "",
        "[V4+ Styles]",
        "Format: Name, Fontname, Fontsize, PrimaryColour, OutlineColour, BackColour, Bold, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV",
        "Style: Cap,Arial,78,&H00FFFFFF,&H00000000,&H64000000,1,1,6,0,2,60,60,520",
        "Style: Hook,Arial,88,&H00FFFFFF,&H00B24167,&H00B24167,1,3,18,0,8,60,60,260",
        "Style: Label,Arial,34,&H00FFFFFF,&H00000000,&H80000000,0,3,8,0,9,40,40,60",
        "", "[Events]",
        "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text",
        f"Dialogue: 2,{_ts(0)},{_ts(end_all + 1)},Label,,0,0,0,,{_esc(label)}",
        f"Dialogue: 1,{_ts(0)},{_ts(2.5)},Hook,,0,0,0,,{_esc(hook)}",
    ]
    for i in range(0, len(words), 3):
        chunk = words[i:i + 3]
        text = " ".join(wd for wd, _, _ in chunk).upper()
        lines.append(f"Dialogue: 0,{_ts(chunk[0][1])},{_ts(chunk[-1][2])},Cap,,0,0,0,,{_esc(text)}")
    dest.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return dest


def assemble(clips: list[Path], audio: Path, ass: Path, dest: Path, w: int, h: int, fps: int) -> Path:
    """Scale/crop every clip to w x h, loop clips to cover the voiceover, burn subtitles, mux audio.
    Lip-synced clips are timed to the same voiceover, so the original TTS track is always used."""
    target = duration(audio) + 0.4
    # repeat the clip list until it covers the audio length
    seq, total = [], 0.0
    while total < target:
        for c in clips:
            seq.append(c)
            total += duration(c)
            if total >= target:
                break
    inputs, filters = [], []
    for i, c in enumerate(seq):
        inputs += ["-i", str(c)]
        filters.append(f"[{i}:v]scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h},fps={fps},setsar=1[v{i}]")
    concat = "".join(f"[v{i}]" for i in range(len(seq)))
    ass_path = str(ass).replace("\\", "/").replace(":", "\\:").replace("'", "\\'")
    filters.append(f"{concat}concat=n={len(seq)}:v=1:a=0[cat];[cat]ass='{ass_path}'[out]")
    a_idx = len(seq)
    cmd = ["ffmpeg", "-y", *inputs, "-i", str(audio), "-filter_complex", ";".join(filters),
           "-map", "[out]", "-map", f"{a_idx}:a",
           "-t", f"{target:.2f}", "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p",
           "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", str(dest)]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    return dest
