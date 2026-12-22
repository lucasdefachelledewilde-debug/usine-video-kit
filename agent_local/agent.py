# -*- coding: utf-8 -*-
"""Agent local : lit les ordres dans un depot GitHub prive et publie les resultats."""
import base64, json, os, pathlib, subprocess, sys, time, urllib.request, urllib.error

BASE = pathlib.Path(r"C:\IA_SOCIAL\agent")
CONF = BASE / "config.json"
ETAT = BASE / "traites.json"
LOG = BASE / "agent.log"
PY = r"C:\IA_SOCIAL\venv-usine\Scripts\python.exe"
CONFIG_USINE = r"C:\IA_SOCIAL\usine-video-kit\config\config.json"
RACINE = pathlib.Path(CONFIG_USINE).parent.parent
VERSION = "agent-5"

ENV_USINE = dict(os.environ)
ENV_USINE["PYTHONPATH"] = str(RACINE) + os.pathsep + ENV_USINE.get("PYTHONPATH", "")

sys.path.insert(0, str(BASE))

def log(txt):
    BASE.mkdir(parents=True, exist_ok=True)
    ligne = time.strftime("%Y-%m-%d %H:%M:%S") + " | " + str(txt)
    with LOG.open("a", encoding="utf-8") as f:
        f.write(ligne + "\n")

def charge():
    return json.loads(CONF.read_text(encoding="utf-8"))

def api(methode, chemin, corps=None):
    c = charge()
    url = "https://api.github.com/repos/%s/%s/contents/%s" % (c["owner"], c["repo"], chemin)
    data = json.dumps(corps).encode() if corps is not None else None
    req = urllib.request.Request(url, data=data, method=methode)
    req.add_header("Authorization", "Bearer " + c["token"])
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("User-Agent", "usine-agent")
    if data:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=45) as r:
        corps_rep = r.read().decode()
    return json.loads(corps_rep) if corps_rep.strip() else {}

def lister(chemin):
    try:
        rep = api("GET", chemin)
        return [e for e in rep if e.get("type") == "file"] if isinstance(rep, list) else []
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return []
        raise

def telecharger(chemin):
    rep = api("GET", chemin)
    return base64.b64decode(rep["content"]).decode("utf-8")

def publier(chemin, contenu, message):
    corps = {"message": message,
             "content": base64.b64encode(contenu.encode("utf-8")).decode()}
    try:
        existant = api("GET", chemin)
        corps["sha"] = existant["sha"]
    except urllib.error.HTTPError:
        pass
    api("PUT", chemin, corps)

def executer(cmd):
    """Execute une commande autorisee et renvoie (ok, texte)."""
    nom = cmd.get("commande", "")
    args = cmd.get("arguments", []) or []
    try:
        if nom == "etat":
            p = subprocess.run([PY, "-m", "usine", "--config", CONFIG_USINE, "etat"],
                               capture_output=True, text=True, timeout=600, cwd=str(RACINE), env=ENV_USINE)
            return p.returncode == 0, (p.stdout or "") + (p.stderr or "")
        if nom == "publication-etat":
            p = subprocess.run([PY, "-m", "usine", "--config", CONFIG_USINE, "publication-etat"],
                               capture_output=True, text=True, timeout=600, cwd=str(RACINE), env=ENV_USINE)
            return p.returncode == 0, (p.stdout or "") + (p.stderr or "")
        if nom == "produire":
            compte = args[0] if args else "FeruHistoire"
            p = subprocess.run([PY, "-m", "usine", "--config", CONFIG_USINE, "produire",
                                "--compte", compte],
                               capture_output=True, text=True, timeout=5400, cwd=str(RACINE), env=ENV_USINE)
            return p.returncode == 0, (p.stdout or "") + (p.stderr or "")
        if nom == "mode":
            import priorite
            valeur = args[0] if args else "auto"
            priorite.ecrire_mode(valeur, "commande distante")
            return True, "mode=" + valeur
        if nom == "pause":
            import priorite
            priorite.arreter_usine()
            return True, "usine arretee"
        if nom == "reprendre":
            import priorite
            priorite.demarrer_usine()
            return True, "usine relancee"
        if nom == "priorite":
            import priorite
            o, t = priorite.appliquer()
            return True, "occupe=%s ; %s ; gpu=%s%%" % (o, t, priorite.gpu_charge())
        if nom == "cli":
            p = subprocess.run([PY, "-m", "usine", "--config", CONFIG_USINE] + [str(a) for a in args],
                               capture_output=True, text=True, timeout=1800, cwd=str(RACINE), env=ENV_USINE)
            return p.returncode == 0, (p.stdout or "") + (p.stderr or "")
        if nom == "py":
            code = args[0] if args else ""
            p = subprocess.run([PY, "-c", code], capture_output=True, text=True, timeout=900, cwd=str(RACINE), env=ENV_USINE)
            return p.returncode == 0, (p.stdout or "") + (p.stderr or "")
        if nom == "ping":
            import priorite
            return True, VERSION + " pong ; gpu=%s%% ; usine=%s ; jeu=%s" % (
                priorite.gpu_charge(), priorite.etat_usine(), priorite.jeu_actif())
        return False, "commande inconnue : " + nom
    except Exception as e:
        return False, "erreur : %s" % e

def traites():
    try:
        return set(json.loads(ETAT.read_text(encoding="utf-8")))
    except Exception:
        return set()

def marquer(nom):
    s = traites(); s.add(nom)
    ETAT.parent.mkdir(parents=True, exist_ok=True)
    ETAT.write_text(json.dumps(sorted(s)[-500:]), encoding="utf-8")

def boucle():
    import priorite
    log("agent demarre")
    while True:
        try:
            o, t = priorite.appliquer()
            if o:
                log("priorite : " + t)
            for f in lister("ordres"):
                nom = f["name"]
                if not nom.endswith(".json") or nom in traites():
                    continue
                try:
                    cmd = json.loads(telecharger("ordres/" + nom))
                except Exception as e:
                    log("ordre illisible %s : %s" % (nom, e)); marquer(nom); continue
                log("ordre recu : %s" % nom)
                ok, texte = executer(cmd)
                res = {"ordre": nom, "commande": cmd.get("commande"), "ok": ok,
                       "date": time.strftime("%Y-%m-%d %H:%M:%S"),
                       "sortie": texte[-6000:]}
                publier("resultats/" + nom, json.dumps(res, ensure_ascii=False, indent=2),
                        "resultat " + nom)
                marquer(nom)
                log("ordre traite : %s ok=%s" % (nom, ok))
        except Exception as e:
            log("boucle : %s" % e)
        time.sleep(60)

if __name__ == "__main__":
    boucle()
