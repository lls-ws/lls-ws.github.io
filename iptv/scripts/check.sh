#!/bin/bash
# Etapa Extra: Verificação de links quebrados e codecs (Roku H.264 + AAC)
# Uso: bash scripts/check.sh [profile_name]

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"
FAV_DIR="${BASE_DIR}/favorites"
LOG_DIR="${BASE_DIR}/log"
PROFILES_DIR="${BASE_DIR}/profiles"
PROFILES_TXT="${PROFILES_DIR}/profiles.txt"
MOVE_OFF_PY="${BASE_DIR}/scripts/move-off.py"

TARGET_PROFILE="${1:-}"
HAS_FFPROBE=0
command -v ffprobe >/dev/null 2>&1 && HAS_FFPROBE=1

mkdir -p "${FAV_DIR}" "${LOG_DIR}"
USER_AGENT="Mozilla/5.0 (SmartHub; SMART-TV; U; Linux/SmartTV) AppleWebKit/537.36"

verificar_playlist() {
    local NOME_PERFIL="$1"
    local OUT_M3U="$2"
    local FAV_URLS="$3"
    local BROKEN_LOG="$4"
    local GROUPS_MAP_FILE="$5"

    if [ ! -s "${OUT_M3U}" ]; then
        echo "[AVISO] (${NOME_PERFIL}) Playlist ${OUT_M3U} não encontrada. Pulando..."
        return 1
    fi

    touch "${FAV_URLS}"
    echo "=== Verificando links e codecs [${NOME_PERFIL}] ==="

    local QUEBRADOS_TMP=$(mktemp)
    local TOTAL=0
    local FALHAS=0

    awk -F'#' '
        idx == 1 {
            gsub(/\r/, "", $0)
            if ($0 == "" || $0 ~ /^[[:space:]]*#/) next
            chave = $1 "#" $2
            url_orig = substr($0, length(chave "#") + 1)
            url_base = url_orig; sub(/\?.*$/, "", url_base)
            mapa_exato[url_orig] = chave
            if (!(url_base in mapa_base)) mapa_base[url_base] = chave
            next
        }
        idx == 2 {
            gsub(/\r/, "", $0)
            if ($0 ~ /^#EXTINF/) {
                grupo = "SEM_GRUPO"
                if (match($0, /group-title="[^"]*"/)) grupo = substr($0, RSTART + 13, RLENGTH - 14)
                nome = $0; sub(/.*,/, "", nome)
                next
            }
            if ($0 ~ /^http/) {
                url_m3u = $0; url_m3u_base = url_m3u; sub(/\?.*$/, "", url_m3u_base)
                chave_origem = "DESCONHECIDO#" nome
                if (url_m3u in mapa_exato) chave_origem = mapa_exato[url_m3u]
                else if (url_m3u_base in mapa_base) chave_origem = mapa_base[url_m3u_base]
                print chave_origem "|" grupo "|" nome "|" url_m3u
            }
        }
    ' idx=1 "${FAV_URLS}" idx=2 "${OUT_M3U}" > "${QUEBRADOS_TMP}.list"

    local TOTAL_CANAIS=$(wc -l < "${QUEBRADOS_TMP}.list")

    while IFS='|' read -r CHAVE_ORIGEM GRUPO CANAL URL; do
        ((TOTAL++))
        printf "[%03d/%03d] Testando: %-35s -> " "${TOTAL}" "${TOTAL_CANAIS}" "${CHAVE_ORIGEM}"

        local RESP_TMP=$(mktemp)
        local INFO=$(curl -s -L --connect-timeout 10 --max-time 18 -A "${USER_AGENT}" -w "%{http_code}|%{content_type}" -o "${RESP_TMP}" "${URL}" 2>/dev/null)
        local HTTP_CODE="${INFO%%|*}"
        local CONTENT_TYPE="${INFO#*|}"
        local PRIMEIRA_LINHA=$(head -c 64 "${RESP_TMP}" | tr -d '\0\r' | head -n 1)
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

        if [ "${IS_VALID}" -eq 1 ] && [ "${HAS_FFPROBE}" -eq 1 ]; then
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
        else
            echo "[FALHA: ${MOTIVO}]"
            echo "${CHAVE_ORIGEM}  |  Grupo: [${GRUPO}]  |  Erro: ${MOTIVO}" >> "${QUEBRADOS_TMP}"
            echo "    URL: ${URL}" >> "${QUEBRADOS_TMP}"
            ((FALHAS++))
        fi
    done < "${QUEBRADOS_TMP}.list"

    rm -f "${QUEBRADOS_TMP}.list"
    echo "Resumo [${NOME_PERFIL}]: ${TOTAL} testados | ${FALHAS} com problema"

    local DATA_ATUAL=$(date '+%d/%m/%Y às %H:%M:%S')
    {
        echo "=========================================================="
        echo "Perfil: ${NOME_PERFIL} | Verificação em: ${DATA_ATUAL}"
        echo "Total testado: ${TOTAL} | Com problema: ${FALHAS}"
        echo "=========================================================="
        [ "${FALHAS}" -gt 0 ] && cat "${QUEBRADOS_TMP}" || echo "Nenhum problema encontrado!"
    } > "${BROKEN_LOG}"

    rm -f "${QUEBRADOS_TMP}"
    echo "Relatório salvo em: ${BROKEN_LOG}"

    if [ "${FALHAS}" -gt 0 ] && [ -f "${MOVE_OFF_PY}" ]; then
        python3 "${MOVE_OFF_PY}" "${NOME_PERFIL}" "${BROKEN_LOG}" "${GROUPS_MAP_FILE}"
    fi
    echo ""
}

if [ -n "${TARGET_PROFILE}" ]; then
    if [ "${TARGET_PROFILE}" == "default" ]; then
        verificar_playlist "default" "${BASE_DIR}/LLS_TV.m3u" "${FAV_DIR}/favorites-urls.txt" "${LOG_DIR}/broken-links.log" "${CONFIG_DIR}/groups-map.txt"
    else
        GROUPS_USE="${CONFIG_DIR}/groups-map.txt"
        [ -f "${PROFILES_DIR}/${TARGET_PROFILE}/config/groups-map-${TARGET_PROFILE}.txt" ] && GROUPS_USE="${PROFILES_DIR}/${TARGET_PROFILE}/config/groups-map-${TARGET_PROFILE}.txt"
        verificar_playlist "${TARGET_PROFILE}" "${PROFILES_DIR}/${TARGET_PROFILE}/LLS_TV-${TARGET_PROFILE}.m3u" "${PROFILES_DIR}/${TARGET_PROFILE}/favorites/favorites-urls-${TARGET_PROFILE}.txt" "${LOG_DIR}/broken-links-${TARGET_PROFILE}.log" "${GROUPS_USE}"
    fi
    exit 0
fi

verificar_playlist "default" "${BASE_DIR}/LLS_TV.m3u" "${FAV_DIR}/favorites-urls.txt" "${LOG_DIR}/broken-links.log" "${CONFIG_DIR}/groups-map.txt"

if [ -f "${PROFILES_TXT}" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        prof=$(echo "${line}" | tr -d '\r' | xargs)
        [ -z "${prof}" ] || [[ "${prof}" == \#* ]] && continue
        GROUPS_USE="${CONFIG_DIR}/groups-map.txt"
        [ -f "${PROFILES_DIR}/${prof}/config/groups-map-${prof}.txt" ] && GROUPS_USE="${PROFILES_DIR}/${prof}/config/groups-map-${prof}.txt"
        verificar_playlist "${prof}" "${PROFILES_DIR}/${prof}/LLS_TV-${prof}.m3u" "${PROFILES_DIR}/${prof}/favorites/favorites-urls-${prof}.txt" "${LOG_DIR}/broken-links-${prof}.log" "${GROUPS_USE}"
    done < "${PROFILES_TXT}"
fi
