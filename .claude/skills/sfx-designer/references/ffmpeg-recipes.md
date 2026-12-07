# ffmpeg recipes (each ran on 2026-11-24; ffmpeg from Homebrew)

These recipes produce original procedural layers. Every output is provisional until the owner listens.

| Layer | Command |
|---|---|
| Air whoosh (pink noise, band-limited, fast in, long tail) | `ffmpeg -y -f lavfi -i "anoisesrc=d=0.6:c=pink:a=0.8" -af "highpass=f=300,lowpass=f=6000,afade=t=in:d=0.02,afade=t=out:st=0.15:d=0.45" whoosh.wav` |
| Falling tonal sweep (magic zip) | `ffmpeg -y -f lavfi -i "aevalsrc='0.6*sin(2*PI*(900*t-700*t*t))*exp(-4*t)':d=0.5:s=48000" sweep.wav` |
| Fire crackle bed (brown noise with tremolo) | `ffmpeg -y -f lavfi -i "anoisesrc=d=1.2:c=brown:a=0.9" -af "lowpass=f=900,tremolo=f=11:d=0.7,afade=t=out:st=0.4:d=0.8" crackle.wav` |
| Layer at event times (ms) and limit | `ffmpeg -y -i a.wav -i b.wav -i c.wav -filter_complex "[1]adelay=120\|120[b];[2]adelay=200\|200[c];[0][b][c]amix=inputs=3:normalize=0,alimiter=limit=0.89" mix.wav` |
| Measure loudness and peak | `ffmpeg -nostats -i mix.wav -af ebur128=peak=true -f null - 2>&1 \| grep -E "I:\|Peak:"` |
| Mux onto a Studio capture for audition | `ffmpeg -y -i capture.mp4 -i mix.wav -map 0:v -map 1:a -c:v copy -c:a aac -shortest audition.mp4` |

Test result: the three layers mixed gave 1.4 s, −15.4 LUFS integrated, −0.6 dBFS peak. Ref 1 measured −13.8 LUFS, so −14 to −16 LUFS is a sensible audition target. In-game levels are set by `Sound.Volume`.

Alignment: `adelay` takes the milliseconds from the event sheet. At 30 fps one frame is 33 ms; keep each onset within one frame.
