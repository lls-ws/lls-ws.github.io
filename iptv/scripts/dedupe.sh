#!/bin/bash
# Etapa Extra: Remoção de duplicados por prioridade de provedor + Herança de Logo e ID (Padrão + Perfis)
#
# Autor: Leandro Luiz
# Autor: Modo IA Google

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"
FAV_DIR="${BASE_DIR}/favorites"
LOG_DIR="${BASE_DIR}/log"
PROFILES_DIR="${BASE_DIR}/profiles"
PROFILES_TXT="${PROFILES_DIR}/profiles.txt"

PRIORITY_DEFAULT="${CONFIG_DIR}/providers-priority.txt"
CLEAN_WORDS_DEFAULT="${CONFIG_DIR}/clean-words.txt"

mkdir -p "${CONFIG_DIR}" "${FAV_DIR}" "${LOG_DIR}"

if [ ! -f "${PRIORITY_DEFAULT}" ]; then
    cat << 'EOF' > "${PRIORITY_DEFAULT}"
SamsungTVPlus
LG
TCL
Movieark
WhaleTVPlus
IPTV-org
Redeitv
Olhosnatv
Soultv
EOF
fi

MODO="${1:-check}" # check = apenas simula e gera log | apply = aplica herança e comenta (#) duplicados

executar_dedupe() {
    local NOME_PERFIL="$1"
    local PRIO_FILE="$2"
    local WORDS_FILE="$3"
    local CHANNELS_FILE="$4"
    local IDS_FILE="$5"
    local LOGOS_FILE="$6"
    local LOG_FILE="$7"

    if [ ! -f "${CHANNELS_FILE}" ]; then
        echo "[AVISO] (${NOME_PERFIL}) Arquivo ${CHANNELS_FILE} não encontrado. Pulando..."
        return
    fi

    touch "${IDS_FILE}" "${LOGOS_FILE}"
    echo "=== Dedupe [${NOME_PERFIL}] (Modo: ${MODO}) ==="

    python3 - "${NOME_PERFIL}" "${PRIO_FILE}" "${WORDS_FILE}" "${CHANNELS_FILE}" "${IDS_FILE}" "${LOGOS_FILE}" "${LOG_FILE}" "${MODO}" << 'EOF'
import sys, re, unicodedata
from datetime import datetime

perfil, prio_file, words_file, fav_file, ids_file, logos_file, log_file, modo = sys.argv[1:9]

prioridades = {}
with open(prio_file, "r", encoding="utf-8") as f:
    idx = 1
    for line in f:
        p = line.strip()
        if p and not p.startswith("#"):
            prioridades[p.lower()] = idx
            idx += 1

clean_words = []
try:
    with open(words_file, "r", encoding="utf-8") as f:
        for line in f:
            w = line.strip()
            if w and not w.startswith("#"):
                clean_words.append(re.escape(w))
except FileNotFoundError:
    pass

words_re = re.compile(r"\b(" + "|".join(clean_words) + r")\b", re.IGNORECASE) if clean_words else None

def normalizar_nome(nome):
    s = re.sub(r"^[0-9]+[\s-]*", "", nome)
    s = re.sub(r"[\(\)\[\]\|]", " ", s)
    s = re.sub(r"\s+-\s+", " ", s)
    if words_re:
        s = words_re.sub(" ", s)
    s = "".join(c for c in unicodedata.normalize("NFD", s) if unicodedata.category(c) != "Mn")
    s = re.sub(r"[^a-zA-Z0-9]", "", s).lower()
    return s

def carregar_meta(caminho):
    mapa = {}
    with open(caminho, "r", encoding="utf-8") as f:
        for line in f:
            l = line.rstrip("\r\n")
            if not l or l.startswith("#"): continue
            partes = l.split("#", 2)
            if len(partes) == 3:
                mapa[f"{partes[0]}#{partes[1]}"] = partes[2]
    return mapa

def salvar_meta(caminho, mapa):
    with open(caminho, "w", encoding="utf-8") as f:
        for chave in sorted(mapa.keys(), key=lambda x: x.lower()):
            f.write(f"{chave}#{mapa[chave]}\n")

mapa_ids = carregar_meta(ids_file)
mapa_logos = carregar_meta(logos_file)

with open(fav_file, "r", encoding="utf-8") as f:
    linhas = f.readlines()

ativos = []
for i, l in enumerate(linhas):
    txt = l.strip()
    if txt and not txt.startswith("#") and "#" in txt:
        fonte, canal = txt.split("#", 1)
        ativos.append({
            "norm": normalizar_nome(canal),
            "rank": prioridades.get(fonte.lower(), 999),
            "idx": i,
            "fonte": fonte,
            "canal": canal,
            "chave": f"{fonte}#{canal}"
        })

grupos = {}
for item in ativos:
    grupos.setdefault(item["norm"], []).append(item)

duplicados_para_comentar = set()
relatorio = []
ids_herdados = 0
logos_herdados = 0

for chave_norm, itens in sorted(grupos.items()):
    if len(itens) > 1 and chave_norm != "":
        itens.sort(key=lambda x: (x["rank"], x["idx"]))
        escolhido = itens[0]
        descartados = itens[1:]
        chave_esc = escolhido["chave"]

        relatorio.append(f"Canal Base: [{chave_norm}]")
        relatorio.append(f"  [MANTIDO]    {chave_esc} (Prioridade: {escolhido['rank']})")

        if not mapa_ids.get(chave_esc, "").strip():
            for d in descartados:
                id_dup = mapa_ids.get(d["chave"], "").strip()
                if id_dup:
                    relatorio.append(f"    + ID herdado de [{d['chave']}]: {id_dup}")
                    if modo == "apply":
                        mapa_ids[chave_esc] = id_dup
                    ids_herdados += 1
                    break

        if not mapa_logos.get(chave_esc, "").strip():
            for d in descartados:
                logo_dup = mapa_logos.get(d["chave"], "").strip()
                if logo_dup:
                    relatorio.append(f"    + Logo herdado de [{d['chave']}]: {logo_dup}")
                    if modo == "apply":
                        mapa_logos[chave_esc] = logo_dup
                    logos_herdados += 1
                    break

        for d in descartados:
            relatorio.append(f"  [DUPLICADO]  {d['chave']} (Prioridade: {d['rank']})")
            duplicados_para_comentar.add(d["idx"])
        relatorio.append("")

data_atual = datetime.now().strftime("%d/%m/%Y às %H:%M:%S")
with open(log_file, "w", encoding="utf-8") as f:
    f.write("==========================================================\n")
    f.write(f"Perfil: {perfil} | Data: {data_atual} (Modo: {modo})\n")
    f.write(f"Ativos: {len(ativos)} | Duplicados: {len(duplicados_para_comentar)} | IDs herdados: {ids_herdados} | Logos herdados: {logos_herdados}\n")
    f.write("==========================================================\n")
    f.write(("\n".join(relatorio) + "\n") if relatorio else "Nenhum canal duplicado encontrado!\n")

print(f"  [{perfil}] Duplicados: {len(duplicados_para_comentar)} | IDs: {ids_herdados} | Logos: {logos_herdados} -> {log_file}")

if modo == "apply":
    if ids_herdados > 0:
        salvar_meta(ids_file, mapa_ids)
    if logos_herdados > 0:
        salvar_meta(logos_file, mapa_logos)
    if duplicados_para_comentar:
        novas_linhas = ["#" + l.lstrip() if i in duplicados_para_comentar else l for i, l in enumerate(linhas)]
        with open(fav_file, "w", encoding="utf-8") as f:
            f.writelines(novas_linhas)
EOF
}

# 1. Executa para a playlist padrão (raiz)
executar_dedupe \
    "default" \
    "${PRIORITY_DEFAULT}" \
    "${CLEAN_WORDS_DEFAULT}" \
    "${FAV_DIR}/favorites-channels.txt" \
    "${FAV_DIR}/favorites-ids.txt" \
    "${FAV_DIR}/favorites-logos.txt" \
    "${LOG_DIR}/duplicates.log"

# 2. Executa para cada perfil ativo em profiles/profiles.txt
if [ -f "${PROFILES_TXT}" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        prof=$(echo "${line}" | tr -d '\r' | xargs)
        [ -z "${prof}" ] && continue
        [[ "${prof}" == \#* ]] && continue

        P_CFG_DIR="${PROFILES_DIR}/${prof}/config"
        P_FAV_DIR="${PROFILES_DIR}/${prof}/favorites"

        PRIO_USE="${PRIORITY_DEFAULT}"
        [ -f "${P_CFG_DIR}/providers-priority-${prof}.txt" ] && PRIO_USE="${P_CFG_DIR}/providers-priority-${prof}.txt"

        WORDS_USE="${CLEAN_WORDS_DEFAULT}"
        [ -f "${P_CFG_DIR}/clean-words-${prof}.txt" ] && WORDS_USE="${P_CFG_DIR}/clean-words-${prof}.txt"

        executar_dedupe \
            "${prof}" \
            "${PRIO_USE}" \
            "${WORDS_USE}" \
            "${P_FAV_DIR}/favorites-channels-${prof}.txt" \
            "${P_FAV_DIR}/favorites-ids-${prof}.txt" \
            "${P_FAV_DIR}/favorites-logos-${prof}.txt" \
            "${LOG_DIR}/duplicates-${prof}.log"
    done < "${PROFILES_TXT}"
fi
