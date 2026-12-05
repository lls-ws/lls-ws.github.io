#!/bin/bash
# Etapa 2: Sincronização de IDs, Logos, URLs, Grupos e detecção de novos canais (Padrão + Perfis)
#
# Autor: Leandro Luiz
# Autor: Modo IA Google

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"
TEMP_DIR="${BASE_DIR}/temp"
FAV_DIR="${BASE_DIR}/favorites"
LOG_DIR="${BASE_DIR}/log"
PROFILES_DIR="${BASE_DIR}/profiles"
PROFILES_TXT="${PROFILES_DIR}/profiles.txt"

GROUPS_MAP_DEFAULT="${CONFIG_DIR}/groups-map.txt"
CHANNELS_XML="${CONFIG_DIR}/channels.xml"
NEWS_LOG="${LOG_DIR}/news-channels.log"
TEMP_NAMES="${TEMP_DIR}/channels-names.txt"

mkdir -p "${CONFIG_DIR}" "${TEMP_DIR}" "${FAV_DIR}" "${LOG_DIR}"
touch "${TEMP_NAMES}" "${TEMP_DIR}/channels-ids.txt" "${TEMP_DIR}/channels-logos.txt" "${TEMP_DIR}/channels-urls.txt"

if [ ! -f "${GROUPS_MAP_DEFAULT}" ]; then
    cat << 'EOF' > "${GROUPS_MAP_DEFAULT}"
Séries#Séries|Series|CSI|NCIS|TV Series|FilmRise|Aliens|Sony One Emoções
Clássicos#Clássicos|Classicos|Classic|Classique|Cult|Channel Network
Terror#Terror|Espanto|Halloween|Trash|Medo|Booh!
Suspense#Suspense|Crime|Criminais
Ficção#Sci-Fi|Ficção|Ficcao|Scifi|Dark Matter
Comédia#Comédia|Comedia|Fun
Romance#Romance|Romântica|Romantica|Paixão|Paixao|Luz E Amor|Spark|MyTime
Drama#Drama|Emotion|Touch|Inspiração|Inspiracao|Esperança|Esperanca|Vida Real
Família#Familia|Família|Family|Aventura
Ação#Ação|Acao|Action|Adrenalina|Luta
Variedades#A&E|AXN|Filmzie|Nacionais|Movie Mania|TOP MIX|Sony Channel
Top#AMC|Telecine|Filmelier|Runtime|Cindie|Moviesphere|Film Plus|Netmovies|Sony One Cinema|Sucessos|Studio Universal
EOF
fi

echo "=== 1. Detectando novos canais para news-channels.log ==="

REF_CHANNELS="${TEMP_DIR}/prev-channels.txt"
[ ! -f "${REF_CHANNELS}" ] && REF_CHANNELS="${FAV_DIR}/favorites-channels.txt"

if [ -f "${REF_CHANNELS}" ]; then
    NOVOS_TMP=$(mktemp)

    awk -F'#' '
        idx == 1 {
            gsub(/\r/, "", $0)
            gsub(/\xc2\xa0/, " ", $0)
            gsub(/[[:space:]]+/, " ", $0)
            if ($0 == "") next
            sub(/^[[:space:]]*#/, "", $0)
            chave = tolower($1 "#" $2)
            conhecidos[chave] = 1
            next
        }
        idx == 2 {
            gsub(/\r/, "", $0)
            gsub(/\xc2\xa0/, " ", $0)
            gsub(/[[:space:]]+/, " ", $0)
            if ($0 == "") next
            chave = tolower($1 "#" $2)
            if (!(chave in conhecidos)) {
                novos[$1 "#" $2] = 1
            }
        }
        END {
            for (c in novos) {
                print c
            }
        }
    ' idx=1 "${REF_CHANNELS}" idx=2 "${TEMP_NAMES}" | LC_ALL=C sort -f -u > "${NOVOS_TMP}"

    QTD_NOVOS=$(wc -l < "${NOVOS_TMP}")

    if [ "${QTD_NOVOS}" -gt 0 ]; then
        DATA_ATUAL=$(date '+%d/%m/%Y às %H:%M:%S')
        LOG_TMP=$(mktemp)
        touch "${NEWS_LOG}"

        {
            echo "=========================================================="
            echo "Verificação em: ${DATA_ATUAL} (${QTD_NOVOS} novos canais)"
            echo "=========================================================="
            cat "${NOVOS_TMP}"
            echo ""
            cat "${NEWS_LOG}"
        } > "${LOG_TMP}" && mv "${LOG_TMP}" "${NEWS_LOG}"

        echo "Adicionados ${QTD_NOVOS} novos canais no topo de ${NEWS_LOG}"
    else
        echo "Nenhum canal inédito encontrado nesta verificação."
    fi

    rm -f "${NOVOS_TMP}"
fi

sync_favorite_file() {
    local TARGET_FILE="$1"
    local TEMP_REF_FILE="$2"
    local DEFAULT_VAL="$3"
    local ACTIVE_LIST="$4"

    awk -F'#' -v def="${DEFAULT_VAL}" '
        idx == 1 {
            gsub(/\r/, "", $0)
            if ($0 == "") next
            chave = tolower($1 "#" $2)
            val_tmp = substr($0, length($1 "#" $2 "#") + 1)
            tmp_val[chave] = val_tmp
            next
        }

        idx == 2 {
            gsub(/\r/, "", $0)
            if ($0 == "") next
            chave = tolower($1 "#" $2)
            val_man = substr($0, length($1 "#" $2 "#") + 1)
            if (val_man != "") {
                manual_val[chave] = val_man
            }
            next
        }

        idx == 3 {
            gsub(/\r/, "", $0)
            if ($0 == "") next
            chave = tolower($1 "#" $2)

            val = ""
            if (chave in manual_val) {
                val = manual_val[chave]
            } else if (chave in tmp_val && tmp_val[chave] != "") {
                val = tmp_val[chave]
            } else {
                val = def
            }
            print $1 "#" $2 "#" val
        }
    ' idx=1 "${TEMP_REF_FILE}" idx=2 "${TARGET_FILE}" idx=3 "${ACTIVE_LIST}" > "${TARGET_FILE}.tmp" \
    && mv "${TARGET_FILE}.tmp" "${TARGET_FILE}"
}

# Parte 2: Função processar_perfil e Loop nos Perfis Ativos
processar_perfil() {
    local NOME_PERFIL="$1"
    local GROUPS_MAP_TXT="$2"
    local FAV_CHANNELS="$3"
    local FAV_IDS="$4"
    local FAV_LOGOS="$5"
    local FAV_URLS="$6"
    local FAV_GROUPS="$7"

    if [ ! -f "${FAV_CHANNELS}" ]; then
        echo "[ERRO] (${NOME_PERFIL}) Arquivo ${FAV_CHANNELS} não encontrado!"
        return 1
    fi

    mkdir -p "$(dirname "${FAV_CHANNELS}")"
    touch "${FAV_IDS}" "${FAV_LOGOS}" "${FAV_URLS}" "${FAV_GROUPS}"

    echo "=== 2. Atualizando arquivos de favoritos [${NOME_PERFIL}] ==="

    local ACTIVE_TMP
    ACTIVE_TMP=$(mktemp)
    tr -d '\r' < "${FAV_CHANNELS}" | grep -vE '^[[:space:]]*(#|$)' | LC_ALL=C sort -f -u > "${ACTIVE_TMP}"

    if [ ! -s "${ACTIVE_TMP}" ]; then
        echo "[AVISO] (${NOME_PERFIL}) Nenhum canal ativo encontrado em ${FAV_CHANNELS}."
    fi

    sync_favorite_file "${FAV_IDS}"   "${TEMP_DIR}/channels-ids.txt"   "" "${ACTIVE_TMP}"
    sync_favorite_file "${FAV_LOGOS}" "${TEMP_DIR}/channels-logos.txt" "" "${ACTIVE_TMP}"
    sync_favorite_file "${FAV_URLS}"  "${TEMP_DIR}/channels-urls.txt"  "" "${ACTIVE_TMP}"

    awk -F'#' '
        {
            gsub(/\r/, "", $0)
            if ($0 == "") next
            print $1 "#" $2 "#"
        }
    ' "${FAV_GROUPS}" > "${FAV_GROUPS}.tmp" && mv "${FAV_GROUPS}.tmp" "${FAV_GROUPS}"

    local MAPPED_GROUPS_REF
    MAPPED_GROUPS_REF=$(mktemp)
    awk -F'#' '
        idx == 1 {
            gsub(/\r/, "", $0)
            if ($0 == "" || $0 ~ /^[[:space:]]*#/) next
            grp_nome = $1
            grp_padrao = tolower(substr($0, length(grp_nome "#") + 1))
            if (grp_nome != "" && grp_padrao != "") {
                map_ordem[++total_map] = grp_nome
                map_regex[total_map] = grp_padrao
            }
            next
        }
        idx == 2 {
            gsub(/\r/, "", $0)
            if ($0 == "") next
            canal_low = tolower($2)
            grupo_encontrado = ""
            for (m = 1; m <= total_map; m++) {
                if (canal_low ~ map_regex[m]) {
                    grupo_encontrado = map_ordem[m]
                    break
                }
            }
            print $1 "#" $2 "#" grupo_encontrado
        }
    ' idx=1 "${GROUPS_MAP_TXT}" idx=2 "${ACTIVE_TMP}" > "${MAPPED_GROUPS_REF}"

    sync_favorite_file "${FAV_GROUPS}" "${MAPPED_GROUPS_REF}" "NOGROUP" "${ACTIVE_TMP}"
    rm -f "${MAPPED_GROUPS_REF}" "${ACTIVE_TMP}"

    if [ -f "${CHANNELS_XML}" ]; then
        python3 - "${FAV_IDS}" "${CHANNELS_XML}" << 'EOF'
import sys, re
import xml.etree.ElementTree as ET

fav_ids_file, xml_file = sys.argv[1:3]

def norm(s):
    s = re.sub(r"^\d+\s+", "", s.lower())
    s = re.sub(r"\([^)]*\)|\[[^\]]*\]", "", s)
    return re.sub(r"[^a-z0-9à-ú]+", "", s)

xml_map = {}
for ch in ET.parse(xml_file).findall(".//channel"):
    xid = ch.attrib.get("xmltv_id", "").strip()
    name = (ch.text or "").strip()
    if xid and name:
        xml_map[norm(name)] = xid

linhas = []
with open(fav_ids_file, "r", encoding="utf-8") as f:
    for line in f:
        l = line.rstrip("\r\n")
        if not l:
            continue
        parts = l.split("#", 2)
        if len(parts) == 3:
            prov, canal, cur_id = parts[0], parts[1], parts[2].strip()
            if not cur_id:
                matched = xml_map.get(norm(canal), "")
                if matched:
                    cur_id = matched
                    print(f"  [ID HERDADO DO XML] {prov}#{canal} -> {cur_id}")
            linhas.append(f"{prov}#{canal}#{cur_id}\n")

with open(fav_ids_file, "w", encoding="utf-8") as f:
    f.writelines(linhas)
EOF
    fi

    echo "=== 3. Herdando logos de canais semelhantes [${NOME_PERFIL}] ==="

    python3 - "${FAV_LOGOS}" "${TEMP_DIR}/channels-logos.txt" << 'EOF'
import sys, re

fav_logos_file, temp_logos_file = sys.argv[1:3]

def normalizar(nome):
    n = re.sub(r"^\d+\s+", "", nome.lower())
    n = re.sub(r"\([^)]*\)|\[[^\]]*\]", "", n)
    n = re.sub(r"\b(tv|channel|brasil|brazil|br|hd|sd|720p|1080p|lite|plus|substituto|tcl|lg|pluto)\b", "", n)
    n = re.sub(r"[^a-z0-9à-ú]+", " ", n).strip()
    return n

com_logo = []

for path in [fav_logos_file, temp_logos_file]:
    try:
        with open(path, "r", encoding="utf-8") as f:
            for line in f:
                l = line.rstrip("\r\n")
                parts = l.split("#", 2)
                if len(parts) == 3 and parts[2].strip().startswith("http"):
                    norm = normalizar(parts[1])
                    if norm:
                        com_logo.append((norm, parts[2].strip()))
    except FileNotFoundError:
        pass

linhas = []
with open(fav_logos_file, "r", encoding="utf-8") as f:
    for line in f:
        l = line.rstrip("\r\n")
        if not l:
            continue
        parts = l.split("#", 2)
        if len(parts) == 3:
            linhas.append([parts[0], parts[1], parts[2].strip()])

herdados = 0
for item in linhas:
    prov, canal, url = item
    if not url:
        norm_alvo = normalizar(canal)
        if not norm_alvo:
            continue

        melhor_url = ""
        for norm_ref, ref_url in com_logo:
            if norm_alvo == norm_ref:
                melhor_url = ref_url
                break

        if not melhor_url:
            for norm_ref, ref_url in com_logo:
                if len(norm_alvo) >= 5 and len(norm_ref) >= 5:
                    if norm_alvo in norm_ref or norm_ref in norm_alvo:
                        melhor_url = ref_url
                        break

        if melhor_url:
            item[2] = melhor_url
            herdados += 1
            print(f"  [LOGO HERDADO] {prov}#{canal} -> {melhor_url}")

with open(fav_logos_file, "w", encoding="utf-8") as f:
    for prov, canal, url in linhas:
        f.write(f"{prov}#{canal}#{url}\n")

print(f"Total de logos preenchidos por semelhança: {herdados}")
EOF

    echo "Arquivos sincronizados [${NOME_PERFIL}]:"
    wc -l "${FAV_IDS}" "${FAV_LOGOS}" "${FAV_URLS}" "${FAV_GROUPS}"
}

# 1. Executa para o perfil padrão (raiz)
processar_perfil \
    "default" \
    "${GROUPS_MAP_DEFAULT}" \
    "${FAV_DIR}/favorites-channels.txt" \
    "${FAV_DIR}/favorites-ids.txt" \
    "${FAV_DIR}/favorites-logos.txt" \
    "${FAV_DIR}/favorites-urls.txt" \
    "${FAV_DIR}/favorites-groups.txt" || exit 1

# 2. Executa para cada perfil ativo em profiles/profiles.txt
if [ -f "${PROFILES_TXT}" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        prof=$(echo "${line}" | tr -d '\r' | xargs)
        [ -z "${prof}" ] && continue
        [[ "${prof}" == \#* ]] && continue

        P_CFG_DIR="${PROFILES_DIR}/${prof}/config"
        P_FAV_DIR="${PROFILES_DIR}/${prof}/favorites"

        GROUPS_USE="${GROUPS_MAP_DEFAULT}"
        [ -f "${P_CFG_DIR}/groups-map-${prof}.txt" ] && GROUPS_USE="${P_CFG_DIR}/groups-map-${prof}.txt"

        processar_perfil \
            "${prof}" \
            "${GROUPS_USE}" \
            "${P_FAV_DIR}/favorites-channels-${prof}.txt" \
            "${P_FAV_DIR}/favorites-ids-${prof}.txt" \
            "${P_FAV_DIR}/favorites-logos-${prof}.txt" \
            "${P_FAV_DIR}/favorites-urls-${prof}.txt" \
            "${P_FAV_DIR}/favorites-groups-${prof}.txt"
    done < "${PROFILES_TXT}"
fi
