#!/bin/bash
# Installs the 24/7 Quran YouTube stream. Contains no secrets:
# the YouTube stream key is entered later on the server with: quran-key
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
REPO=https://raw.githubusercontent.com/allmee3/quran-stream/main
D=/opt/quran-stream
apt-get update -y
apt-get install -y ffmpeg curl
mkdir -p "$D"
curl -fsSL "$REPO/bg.jpg" -o "$D/bg.jpg"

# Encode the still image once into a 10 s loop; the stream then copies it (almost no CPU).
ffmpeg -y -hide_banner -loglevel error -loop 1 -framerate 30 -i "$D/bg.jpg" -t 10 \
  -c:v libx264 -preset medium -tune stillimage -pix_fmt yuv420p \
  -g 60 -keyint_min 60 -sc_threshold 0 -b:v 1500k -maxrate 1500k -bufsize 3000k \
  -an -movflags +faststart "$D/loop.mp4"

cat > "$D/run.sh" <<'RUN'
#!/bin/bash
set -a; . /etc/quran-stream.env; set +a
exec ffmpeg -hide_banner -loglevel warning \
  -re -stream_loop -1 -i /opt/quran-stream/loop.mp4 \
  -reconnect 1 -reconnect_streamed 1 -reconnect_on_network_error 1 -reconnect_delay_max 10 \
  -i "$RADIO_URL" \
  -map 0:v -map 1:a -c:v copy -c:a aac -b:a 128k -ar 44100 -ac 2 \
  -f flv "rtmp://a.rtmp.youtube.com/live2/$YT_KEY"
RUN
chmod 755 "$D/run.sh"

cat > /etc/systemd/system/quran-stream.service <<'SVC'
[Unit]
Description=24/7 Quran YouTube live stream
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=/opt/quran-stream/run.sh
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
SVC

cat > /usr/local/bin/quran-key <<'KEY'
#!/bin/bash
# Asks for the YouTube stream key (hidden), saves it readable by root only, starts the stream.
read -rsp "Paste the YouTube stream key, then press Enter: " K; echo
[ -n "$K" ] || { echo "No key entered."; exit 1; }
umask 077
printf 'RADIO_URL=%s\nYT_KEY=%s\n' "https://qurango.net/radio/yasser_aldosari" "$K" > /etc/quran-stream.env
systemctl enable quran-stream >/dev/null 2>&1
systemctl restart quran-stream
sleep 8
if systemctl is-active --quiet quran-stream; then echo "OK: stream is running."; else echo "ERROR: see: journalctl -u quran-stream -n 30"; fi
KEY
chmod 755 /usr/local/bin/quran-key

cat > /usr/local/bin/quran-status <<'ST'
#!/bin/bash
systemctl --no-pager status quran-stream | head -n 5
journalctl -u quran-stream -n 10 --no-pager
ST
chmod 755 /usr/local/bin/quran-status

systemctl daemon-reload
echo "INSTALL DONE"
