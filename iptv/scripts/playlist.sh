#!/bin/bash
# Etapa 3: Montagem da playlist final LLS_TV.m3u (Padrão + Perfis)
#
# Autor: Leandro Luiz
# Autor: Modo IA Google

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"
FAV_DIR="${BASE_DIR}/favorites"
PROFILES_DIR="${BASE_DIR}/profiles"
PROFILES_TXT="${PROFILES_DIR}/profiles.txt"

EPG_DEFAULT="${CONFIG_DIR}/epg.txt"
CLEAN_WORDS_DEFAULT="${CONFIG_DIR}/clean-words.txt"
FORMAT_NAMES_DEFAULT="${CONFIG_DIR}/format-names.txt"
GROUPS_ORDER_DEFAULT="${CONFIG_DIR}/groups-map-order.txt"

mkdir -p "${CONFIG_DIR}"

# Cria config/clean-words.txt padrão se não existir
if [ ! -f "${CLEAN_WORDS_DEFAULT}" ]; then
    cat << 'EOF' > "${CLEAN_WORDS_DEFAULT}"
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
if [ ! -f "${FORMAT_NAMES_DEFAULT}" ]; then
    cat << 'EOF' > "${FORMAT_NAMES_DEFAULT}"
CINDIE
SONY ONE EMOÇÕES
TOP MIX
EOF
fi

# Cria config/groups-map-order.txt padrão se não existir
if [ ! -f "${GROUPS_ORDER_DEFAULT}" ]; then
    cat << 'EOF' > "${GROUPS_ORDER_DEFAULT}"
Filmes
Séries
Ação & Luta
Terror & Suspense
Comédia & Romance
Faroeste & Clássicos
TV & Variedades
EOF
fi

gerar_playlist() {
    local NOME_PERFIL="$1"
    local EPG_TXT="$2"
    local CLEAN_WORDS_TXT="$3"
    local FORMAT_NAMES_TXT="$4"
    local GROUPS_ORDER_TXT="$5"
    local FAV_CHANNELS="$6"
    local FAV_IDS="$7"
    local FAV_LOGOS="$8"
    local FAV_URLS="$9"
    local FAV_GROUPS="${10}"
    local OUT_M3U="${11}"

    if [ ! -f "${FAV_CHANNELS}" ]; then
        echo "[ERRO] (${NOME_PERFIL}) Arquivo ${FAV_CHANNELS} não encontrado!"
        return 1
    fi

    mkdir -p "$(dirname "${OUT_M3U}")"
    touch "${FAV_IDS}" "${FAV_LOGOS}" "${FAV_URLS}" "${FAV_GROUPS}"

    echo "=== Gerando playlist final [${NOME_PERFIL}]: ${OUT_M3U} ==="

    local EPG_URL=""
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

            # Ignora canais do grupo OFF para não entrarem na playlist final .m3u
            if (toupper(grupo) == "OFF") next

            printf "#EXTINF:-1 tvg-id=\"%s\" tvg-logo=\"%s\" group-title=\"%s\",%s\n%s\n", id, logo, grupo, canal, url
            total++

        }
        END {
            print "Playlist gerada com sucesso! Total de canais: " (total + 0) > "/dev/stderr"
        }
    ' idx=1 "${FAV_IDS}" idx=2 "${FAV_LOGOS}" idx=3 "${FAV_URLS}" idx=4 "${FAV_GROUPS}" idx=5 "${FAV_CHANNELS}" >> "${OUT_M3U}"

    echo "Limpando tags, números e palavras configuradas em $(basename "${CLEAN_WORDS_TXT}") [${NOME_PERFIL}]..."

    local WORDS_REGEX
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

    echo "Formatando nomes configurados em $(basename "${FORMAT_NAMES_TXT}") [${NOME_PERFIL}]..."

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

    echo "Ordenando playlist por prioridade de grupos ($(basename "${GROUPS_ORDER_TXT}")) [${NOME_PERFIL}]..."

    python3 - "${GROUPS_ORDER_TXT}" "${OUT_M3U}" << 'EOF'
import sys, re

order_file, m3u_file = sys.argv[1:3]

prioridades = {}
with open(order_file, "r", encoding="utf-8") as f:
    for idx, line in enumerate(f, start=1):
        l = line.strip()
        if not l or l.startswith("#"):
            continue
        grp = re.sub(r"^\d+#", "", l).strip().lower()
        if grp and grp not in prioridades:
            prioridades[grp] = idx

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

entradas.sort(key=lambda x: (x[0], x[1], x[2]))

with open(m3u_file, "w", encoding="utf-8") as f:
    f.write(cabecalho.rstrip("\r\n") + "\n")
    for _, _, _, extinf, url in entradas:
        f.write(f"{extinf}\n{url}\n")

print(f"Playlist ordenada com sucesso! ({len(entradas)} canais organizados)")
EOF
}

# Parte 2: Execução Padrão + Perfis Ativos e Atualização dos Relatórios (docs/*.md)
# 1. Gera a playlist padrão na raiz (LLS_TV.m3u)
gerar_playlist \
    "default" \
    "${EPG_DEFAULT}" \
    "${CLEAN_WORDS_DEFAULT}" \
    "${FORMAT_NAMES_DEFAULT}" \
    "${GROUPS_ORDER_DEFAULT}" \
    "${FAV_DIR}/favorites-channels.txt" \
    "${FAV_DIR}/favorites-ids.txt" \
    "${FAV_DIR}/favorites-logos.txt" \
    "${FAV_DIR}/favorites-urls.txt" \
    "${FAV_DIR}/favorites-groups.txt" \
    "${BASE_DIR}/LLS_TV.m3u" || exit 1

# 2. Gera as playlists de cada perfil ativo em profiles/profiles.txt
if [ -f "${PROFILES_TXT}" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        prof=$(echo "${line}" | tr -d '\r' | xargs)
        [ -z "${prof}" ] && continue
        [[ "${prof}" == \#* ]] && continue

        P_CFG_DIR="${PROFILES_DIR}/${prof}/config"
        P_FAV_DIR="${PROFILES_DIR}/${prof}/favorites"

        EPG_USE="${EPG_DEFAULT}"
        if [ -f "${P_CFG_DIR}/epg-${prof}.txt" ]; then
            EPG_USE="${P_CFG_DIR}/epg-${prof}.txt"
        elif [ -f "${BASE_DIR}/guide.xml" ]; then
            EPG_TMP=$(mktemp)
            echo "LLS_TV#https://github.io{prof}/guide-${prof}.xml" > "${EPG_TMP}"
            EPG_USE="${EPG_TMP}"
        fi

        CLEAN_USE="${CLEAN_WORDS_DEFAULT}"
        [ -f "${P_CFG_DIR}/clean-words-${prof}.txt" ] && CLEAN_USE="${P_CFG_DIR}/clean-words-${prof}.txt"

        FORMAT_USE="${FORMAT_NAMES_DEFAULT}"
        [ -f "${P_CFG_DIR}/format-names-${prof}.txt" ] && FORMAT_USE="${P_CFG_DIR}/format-names-${prof}.txt"

        ORDER_USE="${GROUPS_ORDER_DEFAULT}"
        [ -f "${P_CFG_DIR}/groups-map-order-${prof}.txt" ] && ORDER_USE="${P_CFG_DIR}/groups-map-order-${prof}.txt"

        gerar_playlist \
            "${prof}" \
            "${EPG_USE}" \
            "${CLEAN_USE}" \
            "${FORMAT_USE}" \
            "${ORDER_USE}" \
            "${P_FAV_DIR}/favorites-channels-${prof}.txt" \
            "${P_FAV_DIR}/favorites-ids-${prof}.txt" \
            "${P_FAV_DIR}/favorites-logos-${prof}.txt" \
            "${P_FAV_DIR}/favorites-urls-${prof}.txt" \
            "${P_FAV_DIR}/favorites-groups-${prof}.txt" \
            "${PROFILES_DIR}/${prof}/LLS_TV-${prof}.m3u"
    done < "${PROFILES_TXT}"
fi

rm -f "${EPG_TMP}"

# Sub-bloco 2B: Atualização dos Relatórios
OUT_M3U="${BASE_DIR}/LLS_TV.m3u"
FAV_CHANNELS="${FAV_DIR}/favorites-channels.txt"
FAV_URLS="${FAV_DIR}/favorites-urls.txt"
RESUMO_MD="${BASE_DIR}/docs/m3u-sources.md"

if [ -f "${RESUMO_MD}" ]; then
    python3 -c '
import re, sys

fav_channels, fav_urls, resumo_md = sys.argv[1:4]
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
    "LG": "LG Channels", "IPTV-org": "IPTV-org", "Movieark": "Movieark",
    "WhaleTVPlus": "Whale TV Plus", "Olhosnatv": "Olhosnatv",
    "SamsungTVPlus": "Samsung TV Plus", "Redeitv": "Redeitv",
    "TCL": "TCL TV", "Soultv": "Soul TV"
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
' "${FAV_CHANNELS}" "${FAV_URLS}" "${RESUMO_MD}"
fi

CHANNELS_XML="${CONFIG_DIR}/channels.xml"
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
    "watch.whaletvplus.com": "Whale TV Plus", "mi.tv": "Mi.tv",
    "plex.tv": "Plex TV", "pluto.tv": "Pluto TV", "i.mjh.nz": "Matt Huisman"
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

BALANCO_MD="${BASE_DIR}/docs/channels-summary.md"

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

with open(m3u_path, "r", encoding="utf-8") as f:
    lines = [l.rstrip("\r\n") for l in f]

total = com_epg = sem_epg = series_count = filmes_count = 0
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
            m_num = re.match(r"^(\d+)\s+(.*)$", orig_name)
            item_fmt = f"`{m_num.group(1)}` {nome_limpo}" if m_num else nome_limpo
            sem_epg_por_prov[prov].append(item_fmt)
        i += 2
    else:
        i += 1

with open(md_path, "r", encoding="utf-8") as f:
    md_txt = f.read()

md_txt = re.sub(r"(\|\s*\*\*Total de canais:\*\*\s*\|\s*\*\*)\d+(\*\*\s*cana(?:l|is)\s*\|)", rf"\g<1>{total}\g<2>", md_txt)
md_txt = re.sub(r"(\|\s*\*\*Total com EPG\*\*\s*\|\s*\*\*)\d+(\*\*\s*cana(?:l|is)\s*\|)", rf"\g<1>{com_epg}\g<2>", md_txt)
md_txt = re.sub(r"(\|\s*\*\*Total sem EPG\*\*\s*\|\s*\*\*)\d+(\*\*\s*cana(?:l|is)\s*\|)", rf"\g<1>{sem_epg}\g<2>", md_txt)
md_txt = re.sub(r"(\*\s*\*\*)\d+(\s*cana(?:l|is) de Filmes\*\*)", rf"\g<1>{filmes_count}\g<2>", md_txt)
md_txt = re.sub(r"(\*\s*\*\*)\d+(\s*cana(?:l|is) de Séries\*\*)", rf"\g<1>{series_count}\g<2>", md_txt)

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

# Gera automaticamente guide-<perfil>.xml (e .gz) filtrando o guide.xml global pelos tvg-id de cada perfil
GUIDE_GLOBAL="${BASE_DIR}/guide.xml"

if [ -f "${GUIDE_GLOBAL}" ] && [ -f "${PROFILES_TXT}" ]; then
    python3 - "${GUIDE_GLOBAL}" "${PROFILES_TXT}" "${PROFILES_DIR}" << 'EOF'
import sys, os, re, gzip
import xml.etree.ElementTree as ET

guide_global, profiles_txt, profiles_dir = sys.argv[1:4]

perfis = []
with open(profiles_txt, "r", encoding="utf-8") as f:
    for line in f:
        p = line.strip()
        if p and not p.startswith("#"):
            perfis.append(p)

if not perfis:
    sys.exit(0)

tree_global = ET.parse(guide_global)
root_global = tree_global.getroot()

for prof in perfis:
    m3u_prof = os.path.join(profiles_dir, prof, f"LLS_TV-{prof}.m3u")
    if not os.path.exists(m3u_prof):
        continue

    ids_perfil = set()
    with open(m3u_prof, "r", encoding="utf-8") as f:
        for line in f:
            if line.startswith("#EXTINF"):
                m = re.search(r'tvg-id="([^"]+)"', line)
                if m and m.group(1).strip():
                    ids_perfil.add(m.group(1).strip())

    novo_root = ET.Element("tv", root_global.attrib)

    for ch in root_global.findall("channel"):
        cid = ch.attrib.get("id", "").strip()
        if cid in ids_perfil:
            novo_root.append(ch)

    prog_count = 0
    for prog in root_global.findall("programme"):
        cid = prog.attrib.get("channel", "").strip()
        if cid in ids_perfil:
            novo_root.append(prog)
            prog_count += 1

    out_xml = os.path.join(profiles_dir, prof, f"guide-{prof}.xml")
    out_gz = f"{out_xml}.gz"

    novo_tree = ET.ElementTree(novo_root)
    ET.indent(novo_tree, space="  ")
    novo_tree.write(out_xml, encoding="utf-8", xml_declaration=True)

    with open(out_xml, "rb") as f_in, gzip.open(out_gz, "wb") as f_out:
        f_out.writelines(f_in)

    print(f"EPG filtrado gerado [{prof}]: {out_xml} ({len(ids_perfil)} canais | {prog_count} programas)")
EOF
fi
