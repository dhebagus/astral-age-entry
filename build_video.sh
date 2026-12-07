#!/usr/bin/env bash
# ASTRAL AGE — pilot video generator (60 s, vertical 1080x1920, H.264 + AAC).
# Builds video.mp4 + keyframes.jpg from the 8 original stills in assets/.
# Every asset is original: stills were generated for this entry, audio is
# synthesized with ffmpeg, titles are drawn with ffmpeg. No borrowed media.
# Usage: ./build_video.sh   (run from the repository root)
set -euo pipefail
cd "$(dirname "$0")"

SEG=8.17        # seconds per scene segment
XF=0.75         # crossfade seconds
FPS=30
W=1080; H=1920
FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
mkdir -p build

# --- 1. One Ken Burns segment per still (alternate zoom in / out) ---
for i in 1 2 3 4 5 6 7 8; do
  if [ $((i % 2)) -eq 1 ]; then
    Z="1+0.0005*on"
  else
    Z="1.12-0.0005*on"
  fi
  ffmpeg -v error -y -loop 1 -framerate $FPS -i "assets/scene${i}.webp" \
    -vf "scale=2160:3840,zoompan=z='${Z}':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=245:s=${W}x${H}:fps=${FPS},format=yuv420p" \
    -t $SEG -c:v libx264 -preset medium -crf 21 -pix_fmt yuv420p "build/seg${i}.mp4"
done

# --- 2. Crossfade the 8 segments, add titles + film grain ---
# xfade offsets: each new scene starts at n*(SEG-XF)
XFILTER=$(python3 - <<'PYEOF'
seg, xf = 8.17, 0.75
parts = []
prev = "[0:v]"
for n in range(1, 8):
    off = n * (seg - xf)
    out = f"[x{n}]" if n < 7 else "[xf]"
    parts.append(f"{prev}[{n}:v]xfade=transition=fade:duration={xf}:offset={off:.2f}{out}")
    prev = out
print(";".join(parts))
PYEOF
)
TITLE="drawtext=fontfile=${FONT}:text='ASTRAL AGE':fontsize=96:fontcolor=0xE8D5FF:borderw=2:bordercolor=0x220033:x=(w-text_w)/2:y=h*0.42:alpha='if(lt(t,0.8),0,if(lt(t,1.6),(t-0.8)/0.8,if(lt(t,3.7),1,if(lt(t,4.5),(4.5-t)/0.8,0))))'"
SUB="drawtext=fontfile=${FONT}:text='EPISODE ONE — THE STAR CALLS':fontsize=34:fontcolor=0xBFEFFF:borderw=1:bordercolor=0x220033:x=(w-text_w)/2:y=h*0.47:alpha='if(lt(t,1.2),0,if(lt(t,2.0),(t-1.2)/0.8,if(lt(t,3.7),1,if(lt(t,4.5),(4.5-t)/0.8,0))))'"
ENDC="drawtext=fontfile=${FONT}:text='THE JOURNEY CONTINUES':fontsize=40:fontcolor=0xFFE9A8:borderw=1:bordercolor=0x220033:x=(w-text_w)/2:y=h*0.86:alpha='if(lt(t,57),0,if(lt(t,57.8),(t-57)/0.8,1))'"
ffmpeg -v error -y \
  -i build/seg1.mp4 -i build/seg2.mp4 -i build/seg3.mp4 -i build/seg4.mp4 \
  -i build/seg5.mp4 -i build/seg6.mp4 -i build/seg7.mp4 -i build/seg8.mp4 \
  -filter_complex "${XFILTER};[xf]${TITLE},${SUB},${ENDC},noise=alls=6:allf=t,format=yuv420p[v]" \
  -map "[v]" -c:v libx264 -preset medium -crf 28 -pix_fmt yuv420p -r $FPS \
  build/video_nosound.mp4
# (crf 28 keeps the 60 s pilot near ~13 MB so the repository stays small;
#  the crf 21 master would be ~79 MB of film grain for the same picture.)

# --- 3. Original synth-pad + chime audio (60 s, no borrowed music) ---
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 build/video_nosound.mp4)
PAD="0.10*sin(2*PI*110*t)*(0.75+0.25*sin(2*PI*0.07*t))+0.07*sin(2*PI*164.81*t)*(0.75+0.25*sin(2*PI*0.05*t+1))+0.06*sin(2*PI*220*t)+0.04*sin(2*PI*277.18*t)*(0.75+0.25*sin(2*PI*0.11*t+2))+0.03*sin(2*PI*329.63*t)"
CHIME=""
for spec in "440:5" "523.25:13" "587.33:21" "659.25:29" "783.99:37" "880:45" "659.25:52" "440:57.5"; do
  f="${spec%%:*}"; t0="${spec##*:}"
  CHIME="${CHIME}+0.12*if(gt(t,${t0}),sin(2*PI*${f}*(t-${t0}))*exp(-2.5*(t-${t0})),0)"
done
ffmpeg -v error -y -f lavfi -i "aevalsrc='${PAD}${CHIME}':s=44100:d=${DUR}" \
  -af "afade=t=in:st=0:d=1.5,afade=t=out:st=$(python3 -c "print(${DUR}-1.5)"):d=1.5,volume=0.9" \
  -c:a aac -b:a 128k build/audio.m4a

# --- 4. Mux ---
ffmpeg -v error -y -i build/video_nosound.mp4 -i build/audio.m4a \
  -c:v copy -c:a copy -shortest video.mp4

# --- 5. keyframes.jpg — EXACT commands from the competition RULES.txt ---
D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 video.mp4)
for i in 0 1 2 3 4 5 6 7; do
  T=$(awk -v i=$i -v d="$D" 'BEGIN { printf "%.3f", (i + 0.5) * d / 8 }')
  ffmpeg -v error -y -ss "$T" -i video.mp4 -frames:v 1 \
    -vf "scale=248:441:force_original_aspect_ratio=decrease,pad=248:441:(ow-iw)/2:(oh-ih)/2:black" "build/still-$i.png"
done
ffmpeg -v error -y -i build/still-%d.png -vf "tile=4x2:padding=4:color=black" -frames:v 1 -q:v 3 keyframes.jpg
SZ=$(stat -c%s keyframes.jpg)
if [ "$SZ" -gt 1048576 ]; then
  ffmpeg -v error -y -i build/still-%d.png -vf "tile=4x2:padding=4:color=black" -frames:v 1 -q:v 8 keyframes.jpg
  SZ=$(stat -c%s keyframes.jpg)
fi

echo "--- result ---"
ffprobe -v error -show_entries stream=codec_name,width,height -show_entries format=duration,size -of default=noprint_wrappers=1 video.mp4
echo "keyframes.jpg: ${SZ} bytes"
identify keyframes.jpg 2>/dev/null || python3 -c "from PIL import Image; print('keyframes.jpg:', Image.open('keyframes.jpg').size)"
