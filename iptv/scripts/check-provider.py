import re
import shutil
import subprocess
import sys
import urllib.request
from datetime import datetime
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parents[1]
CONFIG_DIR = BASE_DIR / "config"
LOG_DIR = BASE_DIR / "log"
PROVIDER_CHECK = CONFIG_DIR / "provider-check.txt"
SOURCES_TXT = CONFIG_DIR / "sources.txt"

USER_AGENT = "Mozilla/5.0 (SmartHub; SMART-TV; U; Linux/SmartTV) AppleWebKit/537.36"
HAS_FFPROBE = shutil.which("ffprobe") is not None


def carregar_fontes():
    fontes = {}
    if not SOURCES_TXT.exists():
        return fontes
    for line in SOURCES_TXT.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "#" not in line:
            continue
        nome, url = line.split("#", 1)
        fontes[nome.strip()] = url.strip()
    return fontes


def testar_stream(url):
    try:
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=12) as resp:
            code = resp.getcode()
            ctype = (resp.headers.get("Content-Type") or "").lower()
            head = resp.read(64).decode("utf-8", errors="ignore").lstrip()
            if code not in (200, 206):
                return False, f"HTTP {code}"
            if not (head.startswith("#EXTM3U") or any(k in ctype for k in ("video", "octet-stream", "mpegurl"))):
                return False, f"HTTP 200 (CONTEÚDO INVÁLIDO: {ctype})"
    except Exception as e:
        return False, f"ERRO CONEXÃO ({type(e).__name__})"

    if HAS_FFPROBE:
        cmd = [
            "ffprobe", "-v", "error", "-user_agent", USER_AGENT,
            "-show_entries", "stream=codec_name,codec_type",
            "-of", "default=noprint_wrappers=1:nokey=1", url
        ]
        try:
            out = subprocess.check_output(cmd, stderr=subprocess.DEVNULL, timeout=15).decode("utf-8", errors="ignore")
            lines = [l.strip() for l in out.splitlines() if l.strip()]
            streams = list(zip(lines[0::2], lines[1::2]))
            if streams:
                videos = [c for c, t in streams if t == "video"]
                audios = [c for c, t in streams if t == "audio"]
                if "h264" not in videos:
                    return False, f"VÍDEO INCOMPATÍVEL ROKU ({videos if videos else 'sem vídeo'})"
                if "aac" not in audios:
                    return False, f"ÁUDIO INCOMPATÍVEL ROKU ({audios if audios else 'sem áudio AAC'})"
        except Exception:
            pass

    return True, "OK"


def verificar_provedor(prov, src_url):
    out_m3u = BASE_DIR / f"LLS_TV-{prov}.m3u"
    broken_log = LOG_DIR / f"broken-links-{prov}.log"
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    print(f"=== Verificando Provedor [{prov}] -> {out_m3u.name} ===")
    try:
        req = urllib.request.Request(src_url, headers={"User-Agent": USER_AGENT})
        m3u_txt = urllib.request.urlopen(req, timeout=25).read().decode("utf-8", errors="ignore")
    except Exception as e:
        print(f"[ERRO] Falha ao baixar {prov}: {e}")
        return

    canais = []
    extinf = ""
    for line in m3u_txt.splitlines():
        line = line.strip()
        if line.startswith("#EXTINF"):
            extinf = line
        elif line.startswith("http") and extinf:
            m = re.search(r'group-title="([^"]*)"', extinf)
            grupo = m.group(1).strip() if (m and m.group(1).strip()) else "ON"
            nome = extinf.split(",", 1)[-1].strip()
            canais.append((nome, grupo, extinf, line))
            extinf = ""

    on_lines = ["#EXTM3U"]
    off_logs = []
    total = len(canais)

    for idx, (nome, grupo, ext_line, url) in enumerate(canais, 1):
        print(f"[{idx:03d}/{total:03d}] [{prov}] {nome[:32]:<32} -> ", end="", flush=True)
        ok, motivo = testar_stream(url)
        if ok:
            print(f"[ON: {grupo}]")
            if "group-title=" not in ext_line:
                ext_line = ext_line.replace("#EXTINF:-1", f'#EXTINF:-1 group-title="{grupo}"', 1)
            on_lines.extend([ext_line, url])
        else:
            print(f"[OFF: {motivo}] (ignorado)")
            off_logs.append(f"{prov}#{nome}  |  Grupo: [OFF] (orig: {grupo})  |  Erro: {motivo}\n    URL: {url}")

    out_m3u.write_text("\n".join(on_lines) + "\n", encoding="utf-8")

    now = datetime.now().strftime("%d/%m/%Y às %H:%M:%S")
    on_count = (len(on_lines) - 1) // 2
    header = [
        "==========================================================",
        f"Provedor: {prov} | Verificação em: {now}",
        f"Total testado: {total} | ON (salvos): {on_count} | OFF (omitidos): {len(off_logs)}",
        "==========================================================",
    ]
    body = off_logs if off_logs else ["Todos os canais do provedor estão ON!"]
    broken_log.write_text("\n".join(header + body) + "\n", encoding="utf-8")
    print(f"Resumo [{prov}]: {on_count} ON em {out_m3u.name} | {len(off_logs)} OFF omitidos\n")


def main():
    if not PROVIDER_CHECK.exists():
        return
    fontes = carregar_fontes()
    filtro = sys.argv[1] if len(sys.argv) > 1 else ""

    for line in PROVIDER_CHECK.read_text(encoding="utf-8", errors="ignore").splitlines():
        prov = line.strip()
        if not prov or prov.startswith("#"):
            continue
        if filtro and filtro not in ("providers", prov):
            continue
        if prov in fontes:
            verificar_provedor(prov, fontes[prov])
        else:
            print(f"[AVISO] Provedor '{prov}' não encontrado em {SOURCES_TXT.name}")


if __name__ == "__main__":
    main()
