# -*- coding: utf-8 -*-
# Lanceur de secours v2 : SSL assoupli, verrou distinct et file filtree
# pour ne traiter que les ordres du 26/12 23:38 au 27/12 (evite de rejouer les anciens).
import ssl, pathlib, sys, time, traceback
ssl._create_default_https_context = ssl._create_unverified_context
P = r"C:\IA_SOCIAL\agent\agent.py"
try:
    src = pathlib.Path(P).read_text(encoding="utf-8")
except Exception as e:
    print("ERREUR lecture agent.py :", e)
    time.sleep(30)
    sys.exit(1)
if "UsineAgentGlobalV6" not in src:
    print("ERREUR : nom de verrou introuvable dans", P)
    time.sleep(30)
    sys.exit(1)
old_line = 'if not nom.endswith(".json") or nom in traites():'
new_line = 'if not nom.endswith(".json") or nom in traites() or not (nom >= "2026-12-26-2338" and nom < "2026-12-28"):'
if old_line not in src:
    print("ERREUR : filtre de file introuvable dans", P)
    time.sleep(30)
    sys.exit(1)
src = src.replace("UsineAgentGlobalV6", "UsineAgentGlobalV6_secours")
src = src.replace(old_line, new_line)
print("Lanceur de secours v2 : verrou distinct, SSL assoupli, file filtree du 26/12 23:38 au 27/12, demarrage de l'agent...")
sys.argv = [P]
g = {"__name__": "__main__", "__file__": P}
try:
    exec(compile(src, P, "exec"), g)
except SystemExit:
    raise
except Exception:
    traceback.print_exc()
    time.sleep(30)
