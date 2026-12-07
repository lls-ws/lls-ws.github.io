#!/bin/bash
# Script Gerenciador Principal - IPTV
#
# Autor: Leandro Luiz
# Autor: Modo IA Google

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEXT_EDITOR="featherpad"

# Diretórios
CONFIG_DIR="${BASE_DIR}/config"
SCRIPTS_DIR="${BASE_DIR}/scripts"
FAV_DIR="${BASE_DIR}/favorites"
LOG_DIR="${BASE_DIR}/log"
PROFILES_DIR="${BASE_DIR}/profiles"
PROFILES_TXT="${PROFILES_DIR}/profiles.txt"

# Scripts das etapas
SCRIPT_DOWNLOAD="${SCRIPTS_DIR}/download.sh"
SCRIPT_FAVORITES="${SCRIPTS_DIR}/favorites.sh"
SCRIPT_PLAYLIST="${SCRIPTS_DIR}/playlist.sh"
SCRIPT_GITHUB="${SCRIPTS_DIR}/github.sh"
SCRIPT_CHECK="${SCRIPTS_DIR}/check.sh"
SCRIPT_DEDUPE="${SCRIPTS_DIR}/dedupe.sh"
SCRIPT_INSTALL="${SCRIPTS_DIR}/install.sh"

# Logs
FILE_DUPLICATES_LOG="${LOG_DIR}/duplicates.log"
FILE_NEWS_LOG="${LOG_DIR}/news-channels.log"
FILE_BROKEN_LOG="${LOG_DIR}/broken-links.log"

# Arquivos de configuração e edição
FILE_SOURCES="${CONFIG_DIR}/sources.txt"
FILE_EPG="${CONFIG_DIR}/epg.txt"
FILE_README="${BASE_DIR}/README.md"
FILE_PRIORITY="${CONFIG_DIR}/providers-priority.txt"
FILE_GROUPS_MAP="${CONFIG_DIR}/groups-map.txt"
FILE_GROUPS_ORDER="${CONFIG_DIR}/groups-map-order.txt"

FILE_FAV_CHANNELS="${FAV_DIR}/favorites-channels.txt"
FILE_FAV_IDS="${FAV_DIR}/favorites-ids.txt"
FILE_FAV_LOGOS="${FAV_DIR}/favorites-logos.txt"
FILE_FAV_URLS="${FAV_DIR}/favorites-urls.txt"
FILE_FAV_GROUPS="${FAV_DIR}/favorites-groups.txt"
FILE_OUT_M3U="${BASE_DIR}/LLS_TV.m3u"

show_help() {
    echo "====================================================================="
    echo "  GERENCIADOR DE PLAYLIST IPTV"
    echo "====================================================================="
    echo "Uso: bash $0 {comando}"
    echo ""
    echo "Comandos de Execução:"
    echo "  download       -> Baixa listas e atualiza favorites-channels.txt"
    echo "  favorites      -> Sincroniza IDs, Logos, URLs e Grupos (padrão + perfis)"
    echo "  playlist       -> Gera as playlists finais LLS_TV.m3u (padrão + perfis)"
    echo "  all            -> Executa todas as 3 etapas em sequência"
    echo "  update         -> Envia alterações, playlists e perfis para o GitHub"
    echo "  install        -> Instala o atalho desktop LLS TV no menu LXQt/Openbox"
    echo ""
    echo "Comandos de Edição e Visualização:"
    echo "  edit-sources   -> Abre sources.txt e epg.txt no editor"
    echo "  edit-groups    -> Abre groups-map.txt e favorites-groups.txt no editor"
    echo "  edit-config    -> Abre clean-words.txt e format-names.txt no editor"
    echo "  edit-profiles  -> Abre profiles.txt e arquivos de perfis ativos"
    echo "  edit-docs      -> Abre README.md no editor"
    echo "  edit-favs      -> Abre favorites-channels.txt (padrão e perfis)"
    echo "  edit-meta      -> Abre Logos, IDs e URLs para edição manual"
    echo "  news           -> Abre news-channels.log no editor"
    echo "  show           -> Abre a playlist final LLS_TV.m3u (padrão e perfis)"
    echo "  check          -> Testa links da LLS_TV.m3u e gera broken-links.log"
    echo "  disable-broken -> Comenta (#) canais quebrados do broken-links.log"
    echo "  dedupe         -> Lista duplicados (padrão + perfis) em duplicates*.log"
    echo "  dedupe-apply   -> Comenta (#) duplicados mantendo só o melhor provedor"
    echo "  edit-prio      -> Abre providers-priority.txt (padrão e perfis)"
    echo "======================================================================"
}

# Coleta arquivos extras de todos os perfis ativos em profiles/profiles.txt
get_profile_files() {
    local SUBDIR="$1"
    local PREFIX="$2"
    local FOUND=()
    if [ -f "${PROFILES_TXT}" ]; then
        while IFS= read -r line || [ -n "$line" ]; do
            prof=$(echo "${line}" | tr -d '\r' | xargs)
            [ -z "${prof}" ] && continue
            [[ "${prof}" == \#* ]] && continue
            f="${PROFILES_DIR}/${prof}/${SUBDIR}/${PREFIX}-${prof}.txt"
            [ -f "${f}" ] && FOUND+=("${f}")
        done < "${PROFILES_TXT}"
    fi
    echo "${FOUND[@]}"
}

case "$1" in
    download)
        bash "${SCRIPT_DOWNLOAD}"
        ;;
    favorites)
        bash "${SCRIPT_FAVORITES}"
        ;;
    playlist)
        bash "${SCRIPT_PLAYLIST}"
        ;;
    all)
        bash "${SCRIPT_DOWNLOAD}" && \
        bash "${SCRIPT_FAVORITES}" && \
        bash "${SCRIPT_PLAYLIST}"
        ;;
    update)
        bash "${SCRIPT_GITHUB}"
        ;;
    install)
        chmod +x "${SCRIPT_INSTALL}"
        bash "${SCRIPT_INSTALL}"
        ;;
    edit-sources)
        mkdir -p "${CONFIG_DIR}"
        touch "${FILE_SOURCES}" "${FILE_EPG}"
        ${TEXT_EDITOR} "${FILE_SOURCES}" "${FILE_EPG}" &
        ;;
    edit-groups)
        mkdir -p "${CONFIG_DIR}" "${FAV_DIR}"
        touch "${FILE_GROUPS_MAP}" "${FILE_GROUPS_ORDER}" "${FILE_FAV_GROUPS}"
        EXTRA_MAPS=$(get_profile_files "config" "groups-map")
        EXTRA_ORDERS=$(get_profile_files "config" "groups-map-order")
        EXTRA_GRPS=$(get_profile_files "favorites" "favorites-groups")
        ${TEXT_EDITOR} "${FILE_GROUPS_MAP}" "${FILE_GROUPS_ORDER}" "${FILE_FAV_GROUPS}" ${EXTRA_MAPS} ${EXTRA_ORDERS} ${EXTRA_GRPS} &
        ;;
    edit-config)
        mkdir -p "${CONFIG_DIR}"
        touch "${CONFIG_DIR}/clean-words.txt" "${CONFIG_DIR}/format-names.txt"
        EXTRA_CLEAN=$(get_profile_files "config" "clean-words")
        EXTRA_FMT=$(get_profile_files "config" "format-names")
        ${TEXT_EDITOR} "${CONFIG_DIR}/clean-words.txt" "${CONFIG_DIR}/format-names.txt" ${EXTRA_CLEAN} ${EXTRA_FMT} &
        ;;
    edit-profiles)
        mkdir -p "${PROFILES_DIR}"
        touch "${PROFILES_TXT}"
        EXTRA_CH=$(get_profile_files "favorites" "favorites-channels")
        ${TEXT_EDITOR} "${PROFILES_TXT}" ${EXTRA_CH} &
        ;;
    edit-docs)
        touch "${FILE_README}"
        ${TEXT_EDITOR} "${FILE_README}" &
        ;;
    edit-favs)
        if [ ! -f "${FILE_FAV_CHANNELS}" ]; then
            echo "[AVISO] Arquivo não existe ainda. Rode 'bash $0 download' primeiro."
            exit 1
        fi
        EXTRA_CH=$(get_profile_files "favorites" "favorites-channels")
        ${TEXT_EDITOR} "${FILE_FAV_CHANNELS}" ${EXTRA_CH} &
        ;;
    edit-meta)
        if [ ! -f "${FILE_FAV_LOGOS}" ]; then
            echo "[AVISO] Arquivos não existem ainda. Rode 'bash $0 favorites' primeiro."
            exit 1
        fi
        ${TEXT_EDITOR} "${FILE_FAV_LOGOS}" "${FILE_FAV_IDS}" "${FILE_FAV_URLS}" &
        ;;
    news)
        if [ ! -f "${FILE_NEWS_LOG}" ]; then
            echo "[AVISO] Arquivo news-channels.log ainda não existe (nenhum canal novo registrado)."
            exit 1
        fi
        ${TEXT_EDITOR} "${FILE_NEWS_LOG}" &
        ;;
    show)
        if [ ! -f "${FILE_OUT_M3U}" ]; then
            echo "[AVISO] Playlist final não encontrada. Rode 'bash $0 playlist' primeiro."
            exit 1
        fi
        M3U_FILES=("${FILE_OUT_M3U}")
        if [ -f "${PROFILES_TXT}" ]; then
            while IFS= read -r line || [ -n "$line" ]; do
                prof=$(echo "${line}" | tr -d '\r' | xargs)
                [ -z "${prof}" ] && continue
                [[ "${prof}" == \#* ]] && continue
                [ -f "${PROFILES_DIR}/${prof}/LLS_TV-${prof}.m3u" ] && M3U_FILES+=("${PROFILES_DIR}/${prof}/LLS_TV-${prof}.m3u")
            done < "${PROFILES_TXT}"
        fi
        ${TEXT_EDITOR} "${M3U_FILES[@]}" &
        ;;
    check)
        bash "${SCRIPT_CHECK}"
        if [ -f "${FILE_BROKEN_LOG}" ]; then
            ${TEXT_EDITOR} "${FILE_BROKEN_LOG}" &
        fi
        ;;
    disable-broken)
        if [ ! -f "${FILE_BROKEN_LOG}" ]; then
            echo "[AVISO] Arquivo broken-links.log não encontrado. Rode 'bash $0 check' primeiro."
            exit 1
        fi

        awk -F'  \\|  ' '
            idx == 1 {
                gsub(/\r/, "", $0)
                if ($0 ~ /^[A-Za-z0-9_-]+#/) {
                    quebrados[tolower($1)] = 1
                }
                next
            }
            idx == 2 {
                gsub(/\r/, "", $0)
                if ($0 != "" && $0 !~ /^[[:space:]]*#/ && (tolower($0) in quebrados)) {
                    print "#" $0
                    desativados++
                } else {
                    print $0
                }
            }
            END {
                print "Canais quebrados desativados (#) em favorites-channels.txt: " (desativados + 0) > "/dev/stderr"
            }
        ' idx=1 "${FILE_BROKEN_LOG}" idx=2 "${FILE_FAV_CHANNELS}" > "${FILE_FAV_CHANNELS}.tmp" \
        && mv "${FILE_FAV_CHANNELS}.tmp" "${FILE_FAV_CHANNELS}"
        ;;
    dedupe)
        chmod +x "${SCRIPT_DEDUPE}"
        bash "${SCRIPT_DEDUPE}" check
        LOGS_TO_OPEN=()
        [ -f "${FILE_DUPLICATES_LOG}" ] && LOGS_TO_OPEN+=("${FILE_DUPLICATES_LOG}")
        if [ -f "${PROFILES_TXT}" ]; then
            while IFS= read -r line || [ -n "$line" ]; do
                prof=$(echo "${line}" | tr -d '\r' | xargs)
                [ -z "${prof}" ] && continue
                [[ "${prof}" == \#* ]] && continue
                [ -f "${LOG_DIR}/duplicates-${prof}.log" ] && LOGS_TO_OPEN+=("${LOG_DIR}/duplicates-${prof}.log")
            done < "${PROFILES_TXT}"
        fi
        [ ${#LOGS_TO_OPEN[@]} -gt 0 ] && ${TEXT_EDITOR} "${LOGS_TO_OPEN[@]}" &
        ;;
    dedupe-apply)
        chmod +x "${SCRIPT_DEDUPE}"
        bash "${SCRIPT_DEDUPE}" apply
        ;;
    edit-prio)
        mkdir -p "${CONFIG_DIR}"
        touch "${FILE_PRIORITY}"
        EXTRA_PRIO=$(get_profile_files "config" "providers-priority")
        ${TEXT_EDITOR} "${FILE_PRIORITY}" ${EXTRA_PRIO} &
        ;;
    *)
        show_help
        exit 1
        ;;
esac
