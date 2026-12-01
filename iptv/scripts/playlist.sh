#!/bin/bash
# Etapa 3: Montagem da playlist final LLS_TV.m3u
#
# Autor: Leandro Luiz
# Autor: Modo IA Google

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"
FAV_DIR="${BASE_DIR}/favorites"

EPG_TXT="${CONFIG_DIR}/epg.txt"
CLEAN_WORDS_TXT="${CONFIG_DIR}/clean-words.txt"
FORMAT_NAMES_TXT="${CONFIG_DIR}/format-names.txt"

FAV_CHANNELS="${FAV_DIR}/favorites-channels.txt"
FAV_IDS="${FAV_DIR}/favorites-ids.txt"
FAV_LOGOS="${FAV_DIR}/favorites-logos.txt"
FAV_URLS="${FAV_DIR}/favorites-urls.txt"
FAV_GROUPS="${FAV_DIR}/favorites-groups.txt"
OUT_M3U="${BASE_DIR}/LLS_TV.m3u"

if [ ! -f "${FAV_CHANNELS}" ]; then
    echo "[ERRO] Arquivo ${FAV_CHANNELS} não encontrado!"
    exit 1
fi

mkdir -p "${CONFIG_DIR}"
touch "${FAV_IDS}" "${FAV_LOGOS}" "${FAV_URLS}" "${FAV_GROUPS}"

# Cria config/clean-words.txt padrão se não existir
if [ ! -f "${CLEAN_WORDS_TXT}" ]; then
    cat << 'EOF' > "${CLEAN_WORDS_TXT}"
Brasil
Portuguese
LITE
TV
Pluto
CANAL 4 FILMES
Grátis
Gratuitas
Brazil
Soul
HD
E Filmes
EOF
fi

# Cria config/format-names.txt padrão se não existir
if [ ! -f "${FORMAT_NAMES_TXT}" ]; then
    cat << 'EOF' > "${FORMAT_NAMES_TXT}"
CINDIE
SONY ONE EMOÇÕES
TOP MIX
EOF
fi

echo "=== Gerando playlist final: ${OUT_M3U} ==="

EPG_URL=""
if [ -s "${EPG_TXT}" ]; then
    EPG_URL=$(tr -d '\r' < "${EPG_TXT}" | grep -vE '^[[:space:]]*(#|$)' | head -n 1 | cut -d '#' -f 2-)
fi

if [ -n "${EPG_URL}" ]; then
    echo "#EXTM3U x-tvg-url=\"${EPG_URL}\"" > "${OUT_M3U}"
else
    echo "#EXTM3U" > "${OUT_M3U}"
fi

awk -F'#' '
    idx == 1 { gsub(/\r/, "", $0); if ($0 != "") ids[tolower($1 "#" $2)] = substr($0, length($1 "#" $2 "#") + 1); next }
    idx == 2 { gsub(/\r/, "", $0); if ($0 != "") logos[tolower($1 "#" $2)] = substr($0, length($1 "#" $2 "#") + 1); next }
    idx == 3 { gsub(/\r/, "", $0); if ($0 != "") urls[tolower($1 "#" $2)] = substr($0, length($1 "#" $2 "#") + 1); next }
    idx == 4 { gsub(/\r/, "", $0); if ($0 != "") groups[tolower($1 "#" $2)] = substr($0, length($1 "#" $2 "#") + 1); next }

    idx == 5 {
        gsub(/\r/, "", $0)
        if ($0 == "" || $0 ~ /^[[:space:]]*#/) next

        fonte = $1
        canal = $2
        chave = tolower(fonte "#" canal)

        url = (chave in urls) ? urls[chave] : ""
        if (url == "" || url !~ /^https?:\/\//) {
            print "[AVISO] Canal sem URL http válida ignorado: " canal " (" fonte ")" > "/dev/stderr"
            next
        }


        # 1. Links Ottera com network_id: mantém apenas até network_id=XXXX
        if (url ~ /stream\.ads\.ottera\.tv\/playlist\.m3u8\?network_id=[0-9]+/) {
            sub(/&.*$/, "", url)
        }
        # 2. Links Xumo/CloudFront da LG: mantém identificação inicial e corta a partir de &ads.did=
        else if (url ~ /cloudfront\.net\/hls\/master\.m3u8\?.*xumo_channelId=/) {
            sub(/&ads\.did=.*$/, "", url)
        }
        # 3. Links NewID (Cindie LG): mantém apikey/auth e corta a partir de &ads.live=
        else if (url ~ /ads\.its-newid\.net\/api\/manifest\.m3u8/) {
            sub(/&ads\.live=.*$/, "", url)
        }
        # 4. Links com placeholders/trackers que NÃO usam API de passthrough/id na query
        else if (url ~ /\?/ && url !~ /xumo_channelId=/ && url !~ /channel_id=/ && url !~ /[\?&]id=/) {
            if (url ~ /\[.*\]/ || url ~ /\{\{.*\}\}/ || url ~ /REPLACE_ME/ || url ~ /[\?&]ads\./ || url ~ /[\?&]tag_id=/) {
                sub(/\?.*$/, "", url)
            }
        }

        id    = (chave in ids)    ? ids[chave]    : ""
        logo  = (chave in logos)  ? logos[chave]  : ""
        grupo = (chave in groups && groups[chave] != "") ? groups[chave] : "NOGROUP"

        printf "#EXTINF:-1 tvg-id=\"%s\" tvg-logo=\"%s\" group-title=\"%s\",%s\n%s\n", id, logo, grupo, canal, url
        total++
    }
    END {
        print "Playlist gerada com sucesso! Total de canais: " (total + 0) > "/dev/stderr"
    }
' idx=1 "${FAV_IDS}" idx=2 "${FAV_LOGOS}" idx=3 "${FAV_URLS}" idx=4 "${FAV_GROUPS}" idx=5 "${FAV_CHANNELS}" >> "${OUT_M3U}"

echo "Limpando tags, números e palavras configuradas em clean-words.txt..."

WORDS_REGEX=$(tr -d '\r' < "${CLEAN_WORDS_TXT}" | grep -vE '^[[:space:]]*(#|$)' | sed 's/[.[\*^$()+?{|/]/\\&/g' | paste -sd '|' -)

sed -i -E '/^#EXTINF/ {
    h
    s/,[^,]*$//
    x
    s/^.*,//
    s/^[0-9]+[[:space:]-]*//
    s/\(//g
    s/\)//g
    s/\[//g
    s/\]//g
    s/\|//g
    s/[[:space:]]+-[[:space:]]+/ /g
    '"${WORDS_REGEX:+s/\\b(${WORDS_REGEX})\\b//g}"'
    s/^[[:space:]]+//g
    s/[[:space:]]{2,}/ /g
    s/[[:space:]]+$//g
    H
    g
    s/\n/,/
}' "${OUT_M3U}"

echo "Formatando nomes configurados em format-names.txt..."

awk '
    idx == 1 {
        gsub(/\r/, "", $0)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
        if ($0 != "" && $0 !~ /^#/) {
            alvo[tolower($0)] = 1
        }
        next
    }
    idx == 2 {
        if ($0 ~ /^#EXTINF/) {
            pos = match($0, /,[^,]*$/)
            inicio = substr($0, 1, pos)
            nome = substr($0, pos + 1)

            if (tolower(nome) in alvo) {
                nome = tolower(nome)
                novo_nome = ""
                for (j = 1; j <= length(nome); j++) {
                    c = substr(nome, j, 1)
                    ant = (j == 1) ? " " : substr(nome, j - 1, 1)
                    if (ant == " ") {
                        c = toupper(c)
                    }
                    novo_nome = novo_nome c
                }
                $0 = inicio novo_nome
            }
        }
        print $0
    }
' idx=1 "${FORMAT_NAMES_TXT}" idx=2 "${OUT_M3U}" > "${OUT_M3U}.tmp" && mv "${OUT_M3U}.tmp" "${OUT_M3U}"

echo "Ordenando playlist por prioridade de grupos (groups-map-order.txt)..."

GROUPS_ORDER_TXT="${CONFIG_DIR}/groups-map-order.txt"

if [ ! -f "${GROUPS_ORDER_TXT}" ]; then
    cat << 'EOF' > "${GROUPS_ORDER_TXT}"
Filmes
Séries
Ação & Luta
Terror & Suspense
Comédia & Romance
Faroeste & Clássicos
TV & Variedades
EOF
fi

python3 - "${GROUPS_ORDER_TXT}" "${OUT_M3U}" << 'EOF'
import sys, re

order_file, m3u_file = sys.argv[1:3]

# 1. Carrega prioridades de grupos pela posição da linha
prioridades = {}
with open(order_file, "r", encoding="utf-8") as f:
    for idx, line in enumerate(f, start=1):
        l = line.strip()
        if not l or l.startswith("#"):
            continue
        # Remove prefixo numérico caso exista por engano (ex: "1#Premium" -> "Premium")
        grp = re.sub(r"^\d+#", "", l).strip().lower()
        if grp and grp not in prioridades:
            prioridades[grp] = idx

# 2. Lê cabeçalho e blocos de canais (#EXTINF + URL)
with open(m3u_file, "r", encoding="utf-8") as f:
    linhas = f.readlines()

cabecalho = linhas[0] if linhas and linhas[0].startswith("#EXTM3U") else "#EXTM3U\n"
entradas = []

i = 1 if linhas and linhas[0].startswith("#EXTM3U") else 0
while i < len(linhas):
    l = linhas[i].rstrip("\r\n")
    if l.startswith("#EXTINF"):
        url = linhas[i + 1].rstrip("\r\n") if (i + 1) < len(linhas) else ""
        m_grp = re.search(r'group-title="([^"]*)"', l)
        grupo = m_grp.group(1) if m_grp else "NOGROUP"
        nome = l.rsplit(",", 1)[-1].strip()
        rank = prioridades.get(grupo.lower(), 999)
        entradas.append((rank, grupo.lower(), nome.lower(), l, url))
        i += 2
    else:
        i += 1

# 3. Ordena por: prioridade do grupo -> nome do grupo -> nome do canal
entradas.sort(key=lambda x: (x[0], x[1], x[2]))

# 4. Reescreve LLS_TV.m3u ordenada
with open(m3u_file, "w", encoding="utf-8") as f:
    f.write(cabecalho.rstrip("\r\n") + "\n")
    for _, _, _, extinf, url in entradas:
        f.write(f"{extinf}\n{url}\n")

print(f"Playlist ordenada com sucesso! ({len(entradas)} canais organizados)")
EOF

# Atualiza automaticamente a contagem de canais por provedor em docs/m3u-sources.md
RESUMO_MD="${BASE_DIR}/docs/m3u-sources.md"

if [ -f "${RESUMO_MD}" ]; then
    python3 -c '
import re, sys

fav_channels = sys.argv[1]
fav_urls = sys.argv[2]
resumo_md = sys.argv[3]

valid_keys = set()
with open(fav_urls, "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("#", 2)
        if len(parts) == 3 and parts[2].startswith("http"):
            valid_keys.add(f"{parts[0]}#{parts[1]}")

counts = {
    "LG": 0, "TCL": 0, "Soultv": 0, "Redeitv": 0,
    "Olhosnatv": 0, "Movieark": 0, "SamsungTVPlus": 0,
    "WhaleTVPlus": 0, "IPTV-org": 0
}

with open(fav_channels, "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line in valid_keys:
            prov = line.split("#", 1)[0]
            if prov in counts:
                counts[prov] += 1

labels = {
    "LG": "LG Channels",
    "IPTV-org": "IPTV-org",
    "Movieark": "Movieark",
    "WhaleTVPlus": "Whale TV Plus",
    "Olhosnatv": "Olhosnatv",
	"SamsungTVPlus": "Samsung TV Plus",    
    "Redeitv": "Redeitv",
    "TCL": "TCL TV",
    "Soultv": "Soul TV"
}

with open(resumo_md, "r", encoding="utf-8") as f:
    md_txt = f.read()

for prov, label in labels.items():
    qtd = counts[prov]
    texto_canal = "1 Canal" if qtd == 1 else f"{qtd} Canais"
    pattern = rf"(\*\*{re.escape(label)} \()\s*\d*\s*Canais?(\)\*\*)"
    md_txt = re.sub(pattern, rf"\g<1>{texto_canal}\g<2>", md_txt)

total_geral = sum(counts.values())
texto_total = "1 canal" if total_geral == 1 else f"{total_geral} canais"
md_txt = re.sub(r"(Total:\s*)\d+\s*cana(?:l|is)", rf"\g<1>{texto_total}", md_txt)

with open(resumo_md, "w", encoding="utf-8") as f:
    f.write(md_txt)

print(f"Resumo de provedores atualizado em: {resumo_md}")
' "${FAV_DIR}/favorites-channels.txt" "${FAV_DIR}/favorites-urls.txt" "${RESUMO_MD}"
fi

# Atualiza automaticamente a contagem de canais por fonte EPG em docs/epg-sources.md
CHANNELS_XML="${BASE_DIR}/config/channels.xml"
EPG_MD="${BASE_DIR}/docs/epg-sources.md"

if [ -f "${CHANNELS_XML}" ] && [ -f "${EPG_MD}" ]; then
    python3 -c '
import re, sys
import xml.etree.ElementTree as ET
from collections import Counter

xml_path, epg_md = sys.argv[1], sys.argv[2]
root = ET.parse(xml_path).getroot()

counts = Counter(
    ch.attrib.get("site", "").strip()
    for ch in root.findall(".//channel")
    if ch.attrib.get("site", "").strip()
)

labels = {
    "watch.whaletvplus.com": "Whale TV Plus",
    "mi.tv": "Mi.tv",
    "plex.tv": "Plex TV",
    "pluto.tv": "Pluto TV",
    "i.mjh.nz": "Matt Huisman"
}

with open(epg_md, "r", encoding="utf-8") as f:
    md_txt = f.read()

for site, label in labels.items():
    qtd = counts.get(site, 0)
    texto_canal = "1 Canal" if qtd == 1 else f"{qtd} Canais"
    pattern = rf"(\*\*{re.escape(label)} \()\s*\d*\s*Canais?(\)\*\*)"
    md_txt = re.sub(pattern, rf"\g<1>{texto_canal}\g<2>", md_txt)

total_epg = sum(counts.values())
texto_total = "1 canal" if total_epg == 1 else f"{total_epg} canais"
md_txt = re.sub(r"(Total:\s*)\d+\s*cana(?:l|is)", rf"\g<1>{texto_total}", md_txt)

with open(epg_md, "w", encoding="utf-8") as f:
    f.write(md_txt)

print(f"Resumo de EPG atualizado em: {epg_md} (Total: {total_epg})")
' "${CHANNELS_XML}" "${EPG_MD}"
fi

# Atualiza automaticamente o Balanço Final da Lista (LLS_TV.m3u)
BALANCO_MD="${BASE_DIR}/docs/channels-summary.md" # <--- Ajuste se o nome do .md for outro

if [ -f "${OUT_M3U}" ] && [ -f "${BALANCO_MD}" ]; then
    python3 -c '
import re, sys, os
import xml.etree.ElementTree as ET
from collections import defaultdict

m3u_path, fav_urls_path, fav_ch_path, md_path, xml_path = sys.argv[1:6]

xml_ids = set()
if os.path.exists(xml_path):
    xml_ids = {
        ch.attrib.get("xmltv_id", "").strip()
        for ch in ET.parse(xml_path).findall(".//channel")
        if ch.attrib.get("xmltv_id", "").strip()
    }

# 1. Mapeia URL -> (Provedor, Nome Original com numero se houver)
url_to_meta = {}
active_keys = set()
with open(fav_ch_path, "r", encoding="utf-8") as f:
    for line in f:
        l = line.strip()
        if l and not l.startswith("#"):
            active_keys.add(l)

with open(fav_urls_path, "r", encoding="utf-8") as f:
    for line in f:
        l = line.strip()
        if not l or l.startswith("#"):
            continue
        parts = l.split("#", 2)
        if len(parts) == 3:
            key = f"{parts[0]}#{parts[1]}"
            if key in active_keys:
                url = parts[2]
                url_base = url.split("?", 1)[0]
                url_to_meta[url] = (parts[0], parts[1])
                if url_base not in url_to_meta:
                    url_to_meta[url_base] = (parts[0], parts[1])

# 2. Lê LLS_TV.m3u final
with open(m3u_path, "r", encoding="utf-8") as f:
    lines = [l.rstrip("\r\n") for l in f]

total = 0
com_epg = 0
sem_epg = 0
series_count = 0
filmes_count = 0
sem_epg_por_prov = defaultdict(list)

i = 0
while i < len(lines):
    l = lines[i]
    if l.startswith("#EXTINF"):
        url = lines[i + 1] if (i + 1) < len(lines) else ""
        total += 1

        m_id = re.search(r"tvg-id=\"([^\"]*)\"", l)
        tvg_id = m_id.group(1).strip() if m_id else ""

        m_grp = re.search(r"group-title=\"([^\"]*)\"", l)
        grupo = m_grp.group(1).strip() if m_grp else ""

        nome_limpo = l.rsplit(",", 1)[-1].strip()

        if "série" in grupo.lower() or "serie" in grupo.lower():
            series_count += 1
        else:
            filmes_count += 1

        if tvg_id and (not xml_ids or tvg_id in xml_ids):
            com_epg += 1
        else:
            sem_epg += 1
            prov, orig_name = url_to_meta.get(url) or url_to_meta.get(url.split("?", 1)[0]) or ("Outros", nome_limpo)
            # Formata codigo numerico inicial se existir (ex: 899 American Classics -> `899` American Classics)
            m_num = re.match(r"^(\d+)\s+(.*)$", orig_name)
            if m_num:
                item_fmt = f"`{m_num.group(1)}` {nome_limpo}"
            else:
                item_fmt = nome_limpo
            sem_epg_por_prov[prov].append(item_fmt)
        i += 2
    else:
        i += 1

with open(md_path, "r", encoding="utf-8") as f:
    md_txt = f.read()

# Atualiza tabela de totais
md_txt = re.sub(r"(\|\s*\*\*Total de canais:\*\*\s*\|\s*\*\*)\d+(\*\*\s*cana(?:l|is)\s*\|)", rf"\g<1>{total}\g<2>", md_txt)
md_txt = re.sub(r"(\|\s*\*\*Total com EPG\*\*\s*\|\s*\*\*)\d+(\*\*\s*cana(?:l|is)\s*\|)", rf"\g<1>{com_epg}\g<2>", md_txt)
md_txt = re.sub(r"(\|\s*\*\*Total sem EPG\*\*\s*\|\s*\*\*)\d+(\*\*\s*cana(?:l|is)\s*\|)", rf"\g<1>{sem_epg}\g<2>", md_txt)

# Atualiza Nota (Filmes e Séries)
md_txt = re.sub(r"(\*\s*\*\*)\d+(\s*cana(?:l|is) de Filmes\*\*)", rf"\g<1>{filmes_count}\g<2>", md_txt)
md_txt = re.sub(r"(\*\s*\*\*)\d+(\s*cana(?:l|is) de Séries\*\*)", rf"\g<1>{series_count}\g<2>", md_txt)

# Reconstrói a seção ## Lista dos X Canais sem EPG
sec_lines = [f"## Lista dos {sem_epg} Canais sem EPG\n"]
for prov in sorted(sem_epg_por_prov.keys()):
    itens = sorted(sem_epg_por_prov[prov], key=lambda x: re.sub(r"^`\d+`\s*", "", x).lower())
    qtd_p = len(itens)
    lbl_c = "1 canal" if qtd_p == 1 else f"{qtd_p} canais"
    sec_lines.append(f"\n### {prov} ({lbl_c})")
    for it in itens:
        sec_lines.append(f"* {it}")

novo_bloco = "\n".join(sec_lines) + "\n"
md_txt = re.sub(r"## Lista dos \d+ Canais sem EPG[\s\S]*$", novo_bloco, md_txt)

with open(md_path, "w", encoding="utf-8") as f:
    f.write(md_txt)

print(f"Balanço final atualizado em: {md_path} ({total} total | {com_epg} com EPG | {sem_epg} sem EPG)")
' "${OUT_M3U}" "${FAV_URLS}" "${FAV_CHANNELS}" "${BALANCO_MD}" "${CHANNELS_XML}"
fi
