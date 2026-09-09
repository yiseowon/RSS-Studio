"""Prepare original sound cues and caption assets; finish the RSS-exported picture.

Run with the repository .venv/bin/python. No speech or existing music recordings.
"""
from pathlib import Path
import subprocess
import sys
import wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'work/one-note-30s'
FFMPEG = '/opt/homebrew/bin/ffmpeg'
RATE = 48000


def sound():
    rng = np.random.default_rng(80)
    track = np.zeros(RATE * 30, dtype=np.float64)

    def place(start, signal, gain=1):
        offset = round(start * RATE)
        length = min(len(signal), len(track) - offset)
        track[offset:offset + length] += signal[:length] * gain

    def pluck(start, frequency, gain=.14, duration=1.4):
        t = np.arange(int(duration * RATE)) / RATE
        note = sum(np.sin(2 * np.pi * frequency * h * t) * np.exp(-t * (2.2 + h * .5)) / h**1.5 for h in range(1, 9))
        note *= np.minimum(t / .004, 1) * np.minimum((duration - t) / .08, 1)
        place(start, np.tanh(note * 1.8), gain)

    def tap(start, gain=.05):
        t = np.arange(int(.09 * RATE)) / RATE
        place(start, rng.normal(0, 1, len(t)) * np.exp(-t * 85), gain)

    # A tiny original opening figure; leave the caption dialogue mostly quiet.
    for start, frequency in [(0.1, 164.81), (.55, 196), (1, 246.94), (1.5, 329.63)]:
        pluck(start, frequency, .055)
    tap(4.9, .035)
    # Nervous two-beat tick, deadpan bass punctuation, light applause.
    tap(8.7, .018); tap(9.4, .018)
    pluck(14.4, 82.41, .09)
    for start in [21.0, 21.24]:
        t = np.arange(int(.16 * RATE)) / RATE
        place(start, rng.normal(0, 1, len(t)) * np.exp(-t * 30), .045)
    # The promised single guitar note, followed by an original comic tag.
    pluck(24.65, 329.63, .22, 2.5)
    pluck(28.35, 246.94, .07); pluck(28.7, 196, .07)
    fade = int(.35 * RATE)
    track[-fade:] *= np.linspace(1, 0, fade)
    assert np.max(np.abs(track)) < 1, 'Audio would clip'
    stereo = np.stack([track, track * .97], axis=1)
    for number in range(5):
        folder = OUT / f'SH{(number + 1) * 10:03d}'
        folder.mkdir(parents=True, exist_ok=True)
        with wave.open(str(folder / 'sound.wav'), 'wb') as writer:
            writer.setnchannels(2); writer.setsampwidth(2); writer.setframerate(RATE)
            writer.writeframes((stereo[number * 6 * RATE:(number + 1) * 6 * RATE] * 32767).astype('<i2').tobytes())


def captions():
    # Exact frame times match the DialogueCue entries in the RSS project.
    cues = [(12, 132, '니지카  ·  봇치, 오늘은 한 음만 편하게 쳐 봐!'),
            (150, 214, '히토리  ·  한 음…'),
            (216, 284, '그 한 음으로 제 인생이 평가되는 건가요…'),
            (300, 420, '료  ·  실수하면 재즈라고 하면 돼.'),
            (437, 520, '키타  ·  괜찮아! 내가 제일 먼저 박수 칠게!'),
            (523, 572, '히토리  ·  아직 안 쳤는데…!'),
            (624, 670, '니지카  ·  좋아! 이제 두 음!'),
            (674, 716, '히토리  ·  난이도가 두 배…!')]
    folder = OUT / 'captions'
    folder.mkdir(exist_ok=True)
    font = ImageFont.truetype('/System/Library/Fonts/AppleSDGothicNeo.ttc', 44)
    blank = Image.new('RGBA', (1920, 150))
    blank.save(folder / 'blank.png')
    entries, cursor, srt = [], 0, []

    def timestamp(frame):
        ms = round(frame / 24 * 1000)
        return f'{ms//3600000:02}:{ms//60000%60:02}:{ms//1000%60:02},{ms%1000:03}'

    for i, (start, end, text) in enumerate(cues, 1):
        assert cursor <= start < end <= 720
        if start > cursor: entries.append(('blank.png', start - cursor))
        image = blank.copy(); draw = ImageDraw.Draw(image)
        bounds = draw.textbbox((0, 0), text, font=font)
        x = (1920 - (bounds[2] - bounds[0])) / 2
        draw.rounded_rectangle((x - 24, 38, 1920 - x + 24, 112), radius=8, fill=(12, 14, 20, 190))
        draw.text((960, 73), text, font=font, anchor='mm', fill='white', stroke_width=1, stroke_fill=(0, 0, 0, 220))
        filename = f'{i:02}.png'; image.save(folder / filename)
        entries.append((filename, end - start)); cursor = end
        srt.append(f'{i}\n{timestamp(start)} --> {timestamp(end)}\n{text}\n')
    if cursor < 720: entries.append(('blank.png', 720 - cursor))
    assert sum(frames for _, frames in entries) == 720
    concat = ''.join(f"file '{name}'\nduration {frames/24:.9f}\n" for name, frames in entries)
    concat += "file 'blank.png'\n"
    (folder / 'captions.txt').write_text(concat)
    (OUT / '한 음만.srt').write_text('\n'.join(srt))


def finish(source='picture-master.mov', destination='one-note-30s.mp4'):
    subprocess.run([FFMPEG, '-y', '-v', 'error', '-i', str(OUT / source),
                    '-f', 'concat', '-safe', '0', '-i', str(OUT / 'captions/captions.txt'),
                    '-filter_complex', '[1:v]fps=24,format=rgba[s];[0:v][s]overlay=0:930:format=auto[v]',
                    '-map', '[v]', '-map', '0:a?', '-t', '30', '-r', '24', '-c:v', 'libx264', '-crf', '18',
                    '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart',
                    str(OUT / destination)], check=True)


def animatic():
    folder = OUT / 'animatic'
    folder.mkdir(exist_ok=True)
    for i in range(1, 6):
        shot = OUT / f'SH{i * 10:03d}'
        subprocess.run([FFMPEG, '-y', '-v', 'error', '-loop', '1', '-i', str(shot / 'start.png'),
                        '-i', str(shot / 'sound.wav'), '-t', '6', '-vf', 'scale=1920:1080',
                        '-r', '24', '-c:v', 'libx264', '-preset', 'fast', '-crf', '19',
                        '-pix_fmt', 'yuv420p', '-c:a', 'aac', str(folder / f'{i}.mp4')], check=True)
    (folder / 'list.txt').write_text(''.join(f"file '{i}.mp4'\n" for i in range(1, 6)))
    subprocess.run([FFMPEG, '-y', '-v', 'error', '-f', 'concat', '-safe', '0', '-i', str(folder / 'list.txt'),
                    '-c', 'copy', str(OUT / 'animatic-master.mov')], check=True)
    finish('animatic-master.mov', 'one-note-STILL-STORYBOARD-30s.mp4')


if __name__ == '__main__':
    sound(); captions()
    if '--finish' in sys.argv: finish()
    if '--animatic' in sys.argv: animatic()
