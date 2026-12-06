#!/bin/bash
# Etapa Extra: Verificação de links quebrados e codecs (Roku H.264 + AAC)
# Uso: bash scripts/check.sh [profile_name | profiles | provider_name | providers]

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE}")/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"
FAV_DIR="${BASE_DIR}/favorites"
LOG_DIR="${BASE_DIR}/log"
PROFILES_DIR="${BASE_DIR}/profiles"
PROFILES_TXT="${PROFILES_DIR}/profiles.txt"
PROVIDER_CHECK_TXT="${CONFIG_DIR}/provider-check.txt"
MOVE_OFF_PY="${BASE_DIR}/scripts/move-off.py"
CHECK_PROV_PY="${BASE_DIR}/scripts/check-provider.py"

TARGET_ARG="${1:-}"
HAS_FFPROBE=0
command -v ffprobe >/dev/null 2>&1 && HAS_FFPROBE=1

mkdir -p "${FAV_DIR}" "${LOG_DIR}"
USER_AGENT="Mozilla/5.0 (SmartHub; SMART-TV; U; Linux/SmartTV) AppleWebKit/537.36"

atualizar_playlists() {
    if [ -f "${BASE_DIR}/scripts/favorites.sh" ] && [ -f "${BASE_DIR}/scripts/playlist.sh" ]; then
        bash "${BASE_DIR}/scripts/favorites.sh"
        bash "${BASE_DIR}/scripts/playlist.sh"
    fi
}

verificar_perfil() {
    local NOME_PERFIL="$1"
    local FAV_CHANS="$2"
    local FAV_URLS="$3"
    local FAV_GROUPS="$4"
    local BROKEN_LOG="$5"
    local GROUPS_MAP_FILE="$6"

    if [ ! -s "${FAV_CHANS}" ]; then
        echo "[AVISO] (${NOME_PERFIL}) Arquivo ${FAV_CHANS} não encontrado. Pulando..."
        return 1
    fi

    echo "=== Verificando canais ativos (incluindo OFF) [${NOME_PERFIL}] ==="
    local QUEBRADOS_TMP=$(mktemp)
    local OK_TMP=$(mktemp)
    local LISTA_TMP=$(mktemp)
    local TOTAL=0
    local FALHAS=0

    awk -F'#' '
        idx == 1 { gsub(/\r/, "", $0); if ($0 == "" || $0 ~ /^[[:space:]]*#/) next; chave = $1 "#" $2; urls[chave] = substr($0, length(chave "#") + 1); next }
        idx == 2 { gsub(/\r/, "", $0); if ($0 == "" || $0 ~ /^[[:space:]]*#/) next; grupos[$1 "#" $2] = $3; next }
        idx == 3 {
            gsub(/\r/, "", $0); if ($0 == "" || $0 ~ /^[[:space:]]*#/) next; chave = $1 "#" $2
            if (chave in urls && urls[chave] ~ /^http/) {
                grp = (chave in grupos && grupos[chave] != "") ? grupos[chave] : "SEM_GRUPO"
                print chave "|" grp "|" urls[chave]
            }
        }
    ' idx=1 "${FAV_URLS}" idx=2 "${FAV_GROUPS}" idx=3 "${FAV_CHANS}" > "${LISTA_TMP}"

    local TOTAL_CANAIS=$(wc -l < "${LISTA_TMP}")

    while IFS='|' read -r CHAVE_ORIGEM GRUPO URL; do
        ((TOTAL++))
        printf "[%03d/%03d] Testando: %-35s -> " "${TOTAL}" "${TOTAL_CANAIS}" "${CHAVE_ORIGEM}"

        local RESP_TMP=$(mktemp)
        local INFO=$(curl -g -s -L --connect-timeout 10 --max-time 18 -A "${USER_AGENT}" -w "%{http_code}|%{content_type}" -o "${RESP_TMP}" "${URL}" 2>/dev/null)
        local HTTP_CODE="${INFO%%|*}"
        local CONTENT_TYPE="${INFO#*|}"
        local PRIMEIRA_LINHA=$(tr -d '\0\r' < "${RESP_TMP}" | head -c 64 | head -n 1)
        rm -f "${RESP_TMP}"

        local IS_VALID=0
        local MOTIVO=""

        if [[ "${HTTP_CODE}" == "200" || "${HTTP_CODE}" == "206" ]]; then
            if [[ "${PRIMEIRA_LINHA}" == \#EXTM3U* || "${CONTENT_TYPE}" == *video* || "${CONTENT_TYPE}" == *octet-stream* || "${CONTENT_TYPE}" == *mpegurl* ]]; then
                IS_VALID=1
            else
                MOTIVO="HTTP 200 (CONTEÚDO INVÁLIDO: ${CONTENT_TYPE})"
            fi
        else
            MOTIVO="HTTP ${HTTP_CODE}"
            [ "${HTTP_CODE}" == "000" ] && MOTIVO="TIMEOUT / SEM RESPOSTA"
        fi

        if [ "${IS_VALID}" -eq 1 ] && [ "${HAS_FFPROBE}" -eq 1 ] && [ "${NOME_PERFIL}" == "roku" ]; then
            local STREAMS_INFO=$(timeout 15 ffprobe -v error -user_agent "${USER_AGENT}" -show_entries stream=codec_name,codec_type -of default=noprint_wrappers=1:nokey=1 "${URL}" 2>/dev/null | paste - - 2>/dev/null)
            if [ -n "${STREAMS_INFO}" ]; then
                local HAS_H264=$(echo "${STREAMS_INFO}" | awk '$2=="video" && $1=="h264" {print 1; exit}')
                local OTHER_VIDEO=$(echo "${STREAMS_INFO}" | awk '$2=="video" && $1!="h264" {print $1; exit}')
                local HAS_AAC=$(echo "${STREAMS_INFO}" | awk '$2=="audio" && $1=="aac" {print 1; exit}')
                local OTHER_AUDIO=$(echo "${STREAMS_INFO}" | awk '$2=="audio" && $1!="aac" {print $1; exit}')
                if [ -z "${HAS_H264}" ]; then
                    IS_VALID=0; MOTIVO="VÍDEO INCOMPATÍVEL ROKU (${OTHER_VIDEO:-sem vídeo})"
                elif [ -z "${HAS_AAC}" ]; then
                    IS_VALID=0; MOTIVO="ÁUDIO INCOMPATÍVEL ROKU (${OTHER_AUDIO:-sem áudio AAC})"
                fi
            fi
        fi

        if [ "${IS_VALID}" -eq 1 ]; then
            echo "[OK]"
            echo "${CHAVE_ORIGEM}" >> "${OK_TMP}"
        else
            echo "[FALHA: ${MOTIVO}]"
            echo "${CHAVE_ORIGEM}  |  Grupo: [${GRUPO}]  |  Erro: ${MOTIVO}" >> "${QUEBRADOS_TMP}"
            echo "    URL: ${URL}" >> "${QUEBRADOS_TMP}"
            ((FALHAS++))
        fi
    done < "${LISTA_TMP}"

    rm -f "${LISTA_TMP}"
    echo "Resumo [${NOME_PERFIL}]: ${TOTAL} testados | ${FALHAS} com problema"

    local DATA_ATUAL=$(date '+%d/%m/%Y às %H:%M:%S')
    {
        echo "=========================================================="
        echo "Perfil: ${NOME_PERFIL} | Verificação em: ${DATA_ATUAL}"
        echo "Total testado: ${TOTAL} | Com problema: ${FALHAS}"
        echo "=========================================================="
        [ "${FALHAS}" -gt 0 ] && cat "${QUEBRADOS_TMP}" || echo "Nenhum problema encontrado!"
    } > "${BROKEN_LOG}"

    [ -f "${MOVE_OFF_PY}" ] && python3 "${MOVE_OFF_PY}" "${NOME_PERFIL}" "${BROKEN_LOG}" "${OK_TMP}" "${GROUPS_MAP_FILE}"
    rm -f "${QUEBRADOS_TMP}" "${OK_TMP}"

    echo "Relatório salvo em: ${BROKEN_LOG}"
    echo ""
}

executar_perfil() {
    local P="$1"
    if [ "${P}" == "default" ]; then
        verificar_perfil "default" "${FAV_DIR}/favorites-channels.txt" "${FAV_DIR}/favorites-urls.txt" "${FAV_DIR}/favorites-groups.txt" "${LOG_DIR}/broken-links.log" "${CONFIG_DIR}/groups-map.txt"
    else
        local GMAP="${CONFIG_DIR}/groups-map.txt"
        [ -f "${PROFILES_DIR}/${P}/config/groups-map-${P}.txt" ] && GMAP="${PROFILES_DIR}/${P}/config/groups-map-${P}.txt"
        verificar_perfil "${P}" "${PROFILES_DIR}/${P}/favorites/favorites-channels-${P}.txt" "${PROFILES_DIR}/${P}/favorites/favorites-urls-${P}.txt" "${PROFILES_DIR}/${P}/favorites/favorites-groups-${P}.txt" "${LOG_DIR}/broken-links-${P}.log" "${GMAP}"
    fi
}

executar_todos_perfis() {
    if [ -f "${PROFILES_TXT}" ]; then
        while IFS= read -r line || [ -n "$line" ]; do
            prof=$(echo "${line}" | tr -d '\r' | xargs)
            [ -z "${prof}" ] || [[ "${prof}" == \#* ]] && continue
            executar_perfil "${prof}"
        done < "${PROFILES_TXT}"
    fi
}

if [ -n "${TARGET_ARG}" ]; then
    if [ "${TARGET_ARG}" == "providers" ] || grep -qxF "${TARGET_ARG}" "${PROVIDER_CHECK_TXT}" 2>/dev/null; then
        python3 "${CHECK_PROV_PY}" "${TARGET_ARG}"
    elif [ "${TARGET_ARG}" == "profiles" ]; then
        executar_todos_perfis
        atualizar_playlists
    else
        executar_perfil "${TARGET_ARG}"
        [ "${TARGET_ARG}" != "default" ] && atualizar_playlists
    fi
    exit 0
fi

executar_perfil "default"
executar_todos_perfis
atualizar_playlists
[ -f "${CHECK_PROV_PY}" ] && python3 "${CHECK_PROV_PY}"
