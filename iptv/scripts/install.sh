#!/bin/bash
# Instala o atalho lls_tv.desktop no menu customizado LXQt/Openbox

APP_DIR="${HOME}/.local/share/applications"
DESKTOP_FILE="${APP_DIR}/lls_tv.desktop"
MENU_FILE="${HOME}/.config/lxqt/lxqt-lls.menu"

mkdir -p "${APP_DIR}"

cat << 'EOF' > "${DESKTOP_FILE}"
[Desktop Entry]
Version=1.0
Name=LLS TV
Name[pt_BR]=LLS TV
GenericName=Canais IPTV
GenericName[pt_BR]=Canais IPTV
Comment=FAST TV BR
Comment[pt_BR]=FAST TV BR
Keywords=multimedia;video;player;gtk;iptv;tv;
Categories=AudioVideo;Video;Player;TV;
Exec=mpv --fs --playlist=https://lls-ws.github.io/iptv/profiles/samsung/LLS_TV-samsung.m3u
Terminal=false
X-MultipleArgs=false
Type=Application
Icon=tv
MimeType=application/m3u;
StartupNotify=true
EOF

chmod +x "${DESKTOP_FILE}"
echo "[OK] Atalho criado em: ${DESKTOP_FILE}"

if [ -f "${MENU_FILE}" ]; then
    if ! grep -q "lls_tv.desktop" "${MENU_FILE}"; then
        cp "${MENU_FILE}" "${MENU_FILE}.bak"
        python3 - "${MENU_FILE}" << 'PY'
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
alvo = "<Filename>audacious.desktop</Filename>"
novo = alvo + "\n\t\t\t<Filename>lls_tv.desktop</Filename>"

if alvo in txt:
    txt = txt.replace(alvo, novo, 1)
    p.write_text(txt, encoding="utf-8")
    print("[OK] lls_tv.desktop adicionado em Multimedia no lxqt-lls.menu")
else:
    print("[AVISO] Linha audacious.desktop não encontrada no lxqt-lls.menu")
PY
    else
        echo "[OK] lls_tv.desktop já está registrado em ${MENU_FILE}"
    fi
else
    echo "[AVISO] Arquivo ${MENU_FILE} não encontrado."
fi

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "${APP_DIR}"

#if pgrep -x "lxqt-panel" >/dev/null 2>&1; then
#    killall -HUP lxqt-panel 2>/dev/null || true
#    echo "[OK] Menu do lxqt-panel recarregado."
#fi

lxqt-panel restart
