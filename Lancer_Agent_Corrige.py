# -*- coding: utf-8 -*-
# Lanceur de secours : demarre l'agent local avec verification SSL desactivee
# et un nom de verrou distinct, pour contourner un ancien processus bloque.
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
src = src.replace("UsineAgentGlobalV6", "UsineAgentGlobalV6_secours")
print("Lanceur de secours : verrou distinct, SSL assoupli, demarrage de l'agent...")
sys.argv = [P]
g = {"__name__": "__main__", "__file__": P}
try:
    exec(compile(src, P, "exec"), g)
except SystemExit:
    raise
except Exception:
    traceback.print_exc()
    time.sleep(30)
