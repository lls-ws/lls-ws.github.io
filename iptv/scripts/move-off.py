import re
import sys

if len(sys.argv) < 5:
    sys.exit(1)

perfil = sys.argv[1]
broken_log = sys.argv[2]
ok_log = sys.argv[3]
groups_map_file = sys.argv[4]


def limpar_nome(chave):
    canal = chave.split("#", 1)[1] if "#" in chave else chave
    canal_limpo = re.sub(r"^\d+\s+", "", canal)
    canal_limpo = re.sub(r"\s*\([^)]*\)", "", canal_limpo).strip()
    return canal_limpo


quebrados_timeout = []
try:
    with open(broken_log, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if "#" in line and "|  Grupo:" in line and "|  Erro:" in line:
                erro_parte = line.split("|  Erro:", 1)[1].strip()
                # Move para OFF apenas se for TIMEOUT / SEM RESPOSTA (ignora Erro: HTTP)
                if erro_parte.startswith("TIMEOUT"):
                    chave = line.split("|", 1)[0].strip()
                    nome = limpar_nome(chave)
                    if nome and nome not in quebrados_timeout:
                        quebrados_timeout.append(nome)
except FileNotFoundError:
    pass

online = []
try:
    with open(ok_log, "r", encoding="utf-8") as f:
        for line in f:
            nome = limpar_nome(line.strip())
            if nome and nome not in online:
                online.append(nome)
except FileNotFoundError:
    pass

try:
    with open(groups_map_file, "r", encoding="utf-8") as f:
        linhas = [l.rstrip("\r\n") for l in f]
except FileNotFoundError:
    sys.exit(0)

off_terms = []
outras_linhas = []

for l in linhas:
    if not l.strip() or l.lstrip().startswith("#"):
        outras_linhas.append(l)
        continue
    if "#" in l:
        grp, padrao = l.split("#", 1)
        if grp.strip().upper() == "OFF":
            for t in padrao.split("|"):
                t = t.strip()
                if t and t not in off_terms:
                    off_terms.append(t)
        else:
            outras_linhas.append(l)

removidos = []
novos_off = []
for t in off_terms:
    if any(t.lower() == o.lower() for o in online):
        removidos.append(t)
    else:
        novos_off.append(t)

adicionados = []
for q in quebrados_timeout:
    if not any(q.lower() == t.lower() for t in novos_off):
        novos_off.append(q)
        adicionados.append(q)

if adicionados or removidos:
    resultado = []
    if novos_off:
        resultado.append("OFF#" + "|".join(novos_off))
    resultado.extend(outras_linhas)
    with open(groups_map_file, "w", encoding="utf-8") as f:
        for r in resultado:
            f.write(r + "\n")
    if adicionados:
        print(f"  [OFF -> {perfil}] Movidos para OFF (TIMEOUT): {', '.join(adicionados)}")
    if removidos:
        print(f"  [ON  -> {perfil}] Restaurados de OFF: {', '.join(removidos)}")
