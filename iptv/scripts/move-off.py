import sys
import re

if len(sys.argv) < 4:
    sys.exit(1)

perfil = sys.argv[1]
broken_log = sys.argv[2]
groups_map_file = sys.argv[3]

quebrados = []
try:
    with open(broken_log, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if "#" in line and "|  Grupo:" in line:
                chave = line.split("|", 1)[0].strip()
                if "#" in chave:
                    canal = chave.split("#", 1)[1].strip()
                    canal_limpo = re.sub(r"^\d+\s+", "", canal)
                    canal_limpo = re.sub(r"\s*\([^)]*\)", "", canal_limpo).strip()
                    if canal_limpo and canal_limpo not in quebrados:
                        quebrados.append(canal_limpo)
except FileNotFoundError:
    sys.exit(0)

if not quebrados:
    sys.exit(0)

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

adicionados = []
for q in quebrados:
    if not any(q.lower() == t.lower() for t in off_terms):
        off_terms.append(q)
        adicionados.append(q)

if adicionados:
    nova_linha_off = "OFF#" + "|".join(off_terms)
    resultado = [nova_linha_off] + outras_linhas
    with open(groups_map_file, "w", encoding="utf-8") as f:
        for r in resultado:
            f.write(r + "\n")
    print(f"  [OFF -> {perfil}] Adicionados em {groups_map_file}: {', '.join(adicionados)}")
else:
    print(f"  [OFF -> {perfil}] Todos os canais com falha já estão mapeados em OFF.")
