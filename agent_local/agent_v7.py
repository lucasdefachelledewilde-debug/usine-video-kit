# -*- coding: utf-8 -*-
"""Agent global local v6: ordres GitHub, PowerShell, taches longues, surveillance."""
import base64, json, os, pathlib, shutil, subprocess, sys, time, urllib.request, urllib.error, uuid
import ssl
ssl._create_default_https_context = ssl._create_unverified_context

import ctypes
_VERROU_AGENT = ctypes.windll.kernel32.CreateMutexW(None, False, "UsineAgentGlobalV7")
if ctypes.windll.kernel32.GetLastError() == 183:
    print("agent-6 deja actif")
    sys.exit(0)

BASE = pathlib.Path(r"C:\IA_SOCIAL\agent")
CONF = BASE / "config.json"
ETAT = BASE / "traites.json"
LOG = BASE / "agent.log"
HEART = BASE / "heartbeat.json"
JOBS = BASE / "jobs"
PY = r"C:\IA_SOCIAL\venv-usine\Scripts\python.exe"
CONFIG_USINE = r"C:\IA_SOCIAL\usine-video-kit\config\config.json"
RACINE = pathlib.Path(CONFIG_USINE).parent.parent
VERSION = "agent-7.3"
TUNNEL = r"C:\IA_SOCIAL\Tunnel_Instagram.ps1"
CUTOFF_ORDRES = "2026-12-27-1642"
ENV_USINE = dict(os.environ)
ENV_USINE["PYTHONPATH"] = str(RACINE) + os.pathsep + ENV_USINE.get("PYTHONPATH", "")
sys.path.insert(0, str(BASE))


def log(txt):
    BASE.mkdir(parents=True, exist_ok=True)
    try:
        if LOG.exists() and LOG.stat().st_size > 5000000:
            LOG.replace(LOG.with_suffix(".log.1"))
    except Exception:
        pass
    ligne = time.strftime("%Y-%m-%d %H:%M:%S") + " | " + str(txt)
    with LOG.open("a", encoding="utf-8") as f:
        f.write(ligne + "\n")


def charge():
    return json.loads(CONF.read_text(encoding="utf-8"))


def api(methode, chemin, corps=None):
    c = charge()
    if chemin.startswith("git/"):
        url = "https://api.github.com/repos/%s/%s/%s" % (c["owner"], c["repo"], chemin)
    else:
        url = "https://api.github.com/repos/%s/%s/contents/%s" % (c["owner"], c["repo"], chemin)
    data = json.dumps(corps).encode("utf-8") if corps is not None else None
    cmd = ["curl.exe", "-sS", "-L", "--max-time", "45", "-X", methode,
           "-H", "Authorization: Bearer " + c["token"],
           "-H", "Accept: application/vnd.github+json",
           "-H", "User-Agent: usine-agent",
           "-w", "\n%{http_code}"]
    if data is not None:
        cmd += ["-H", "Content-Type: application/json", "--data-binary", "@-"]
    cmd.append(url)
    p = subprocess.run(cmd, input=data, capture_output=True, timeout=60)
    sortie = p.stdout.decode("utf-8", "replace").rstrip("\r\n")
    code = 0
    corps_rep = sortie
    if "\n" in sortie:
        corps_rep, _sep, sc = sortie.rpartition("\n")
        try:
            code = int(sc.strip())
        except Exception:
            code = 0
            corps_rep = sortie
    if code == 0:
        raise RuntimeError("curl rc=%s %s" % (p.returncode, p.stderr.decode("utf-8", "replace")[:300]))
    if code >= 400:
        raise urllib.error.HTTPError(url, code, "HTTP %s" % code, {}, None)
    return json.loads(corps_rep) if corps_rep.strip() else {}


def lister(chemin):
    try:
        rep = api("GET", "git/trees/main?recursive=1")
        arbre = rep.get("tree", []) if isinstance(rep, dict) else []
        prefixe = chemin.strip("/") + "/"
        out = []
        for e in arbre:
            if e.get("type") == "blob" and e.get("path", "").startswith(prefixe):
                nom = e["path"][len(prefixe):]
                if "/" not in nom:
                    out.append({"name": nom, "type": "file"})
        return out
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return []
        raise


def telecharger(chemin):
    rep = api("GET", chemin)
    return base64.b64decode(rep["content"]).decode("utf-8")


def publier(chemin, contenu, message):
    corps = {"message": message, "content": base64.b64encode(contenu.encode("utf-8")).decode()}
    try:
        corps["sha"] = api("GET", chemin)["sha"]
    except urllib.error.HTTPError:
        pass
    api("PUT", chemin, corps)


def _dec(b):
    if isinstance(b, str):
        return b
    if not b:
        return ""
    try:
        return b.decode("utf-8")
    except Exception:
        return b.decode("cp850", "replace")


def _run(argv, timeout=900):
    p = subprocess.run([str(x) for x in argv], capture_output=True, timeout=timeout, cwd=str(RACINE), env=ENV_USINE)
    return p.returncode == 0, _dec(p.stdout) + _dec(p.stderr)


def statut():
    etat = {"version": VERSION, "pid": os.getpid(), "heure": time.strftime("%Y-%m-%d %H:%M:%S")}
    try:
        d = shutil.disk_usage(str(BASE))
        etat["disque_libre_go"] = round(d.free / 1073741824.0, 1)
    except Exception:
        pass
    taches = {}
    for tn in ["UsineVideoLocale", "UsineAgentDistant", "UsineAgentGlobal", "UsineAgentVeille", "UsineTunnelInstagram"]:
        try:
            r = subprocess.run(["schtasks", "/Query", "/TN", tn, "/FO", "LIST"], capture_output=True, timeout=30)
            txt = _dec(r.stdout)
            lignes = [l.strip() for l in txt.splitlines() if l.strip().startswith(("Statut", "Status", "Prochaine", "Next"))]
            taches[tn] = {"rc": r.returncode, "etat": " | ".join(lignes[:3])}
        except Exception as e:
            taches[tn] = {"erreur": str(e)}
    etat["taches"] = taches
    return True, json.dumps(etat, ensure_ascii=True)


def executer(cmd):
    nom = cmd.get("commande", "")
    args = cmd.get("arguments", []) or []
    try:
        if nom == "etat":
            return _run([PY, "-m", "usine", "--config", CONFIG_USINE, "etat"], 600)
        if nom == "publication-etat":
            return _run([PY, "-m", "usine", "--config", CONFIG_USINE, "publication-etat"], 600)
        if nom == "produire":
            compte = args[0] if args else "FeruHistoire"
            return _run([PY, "-m", "usine", "--config", CONFIG_USINE, "produire", "--compte", compte], 5400)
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
            return _run([PY, "-m", "usine", "--config", CONFIG_USINE] + [str(a) for a in args], 1800)
        if nom == "py":
            code = args[0] if args else ""
            delai = int(args[1]) if len(args) > 1 else 900
            return _run([PY, "-c", code], delai)
        if nom == "ps":
            script = args[0] if args else ""
            delai = int(args[1]) if len(args) > 1 else 900
            r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", script], capture_output=True, timeout=delai, cwd=str(RACINE), env=ENV_USINE)
            return r.returncode == 0, _dec(r.stdout) + _dec(r.stderr)
        if nom == "statut":
            return statut()
        if nom == "lancer":
            argv = args[0] if args and isinstance(args[0], list) else []
            if not argv:
                return False, "lancer: fournir arguments=[ [programme, ...options...] ]"
            autorises = {"ffmpeg", "ffprobe", "melt", "blender", "inkscape", "gimp", "krita", "sox", "magick", "powershell", "cmd"}
            prog = os.path.basename(str(argv[0])).lower()
            if prog.endswith(".exe"):
                prog = prog[:-4]
            if prog not in autorises:
                return False, "programme non autorise: " + prog
            JOBS.mkdir(parents=True, exist_ok=True)
            ident = time.strftime("%Y%m%d-%H%M%S") + "-" + uuid.uuid4().hex[:6]
            journal = JOBS / (ident + ".log")
            with open(str(journal), "wb") as sortie:
                p = subprocess.Popen([str(x) for x in argv], stdout=sortie, stderr=subprocess.STDOUT, cwd=str(RACINE), creationflags=0x08000000)
            meta = {"id": ident, "pid": p.pid, "argv": [str(x) for x in argv], "debut": time.strftime("%Y-%m-%d %H:%M:%S"), "log": str(journal)}
            (JOBS / (ident + ".json")).write_text(json.dumps(meta, ensure_ascii=False), encoding="utf-8")
            return True, "job " + ident + " pid " + str(p.pid)
        if nom == "jobs":
            JOBS.mkdir(parents=True, exist_ok=True)
            sortie = []
            for f in sorted(JOBS.glob("*.json"))[-20:]:
                try:
                    sortie.append(json.loads(f.read_text(encoding="utf-8")))
                except Exception:
                    pass
            return True, json.dumps(sortie, ensure_ascii=False)
        if nom == "capture":
            dossier = BASE / "ecrans"
            dossier.mkdir(parents=True, exist_ok=True)
            fichier = dossier / (time.strftime("%Y%m%d-%H%M%S") + ".png")
            ps = ("Add-Type -AssemblyName System.Windows.Forms,System.Drawing; "
                  "$b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; "
                  "$bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; "
                  "$g=[System.Drawing.Graphics]::FromImage($bmp); "
                  "$g.CopyFromScreen($b.Location,[System.Drawing.Point]::Empty,$b.Size); "
                  "$bmp.Save('" + str(fichier).replace("'", "''") + "',[System.Drawing.Imaging.ImageFormat]::Png)")
            r = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, timeout=60)
            return r.returncode == 0, str(fichier) if r.returncode == 0 else _dec(r.stderr)
        if nom == "ping":
            import priorite
            return True, VERSION + " pong ; gpu=%s%% ; usine=%s ; jeu=%s" % (priorite.gpu_charge(), priorite.etat_usine(), priorite.jeu_actif())
        return False, "commande inconnue : " + nom
    except Exception as e:
        return False, "erreur : %s" % e


def traites():
    try:
        return set(json.loads(ETAT.read_text(encoding="utf-8")))
    except Exception:
        return set()


def marquer(nom):
    s = traites()
    s.add(nom)
    ETAT.parent.mkdir(parents=True, exist_ok=True)
    ETAT.write_text(json.dumps(sorted(s)[-800:]), encoding="utf-8")


def watchdog():
    try:
        r = subprocess.run(["tasklist", "/FI", "IMAGENAME eq cloudflared.exe"], capture_output=True, timeout=30)
        if "cloudflared.exe" not in _dec(r.stdout).lower() and os.path.exists(TUNNEL):
            subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", TUNNEL], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=0x08000000)
            log("watchdog: cloudflared absent, tunnel relance")
    except Exception as e:
        log("watchdog: %s" % e)


def boucle():
    import priorite
    log(VERSION + " demarre pid=" + str(os.getpid()))
    n = 0
    while True:
        try:
            battre()
            o, t = priorite.appliquer()
            if o:
                log("priorite : " + t)
            for f in lister("ordres"):
                nom = f["name"]
                if not nom.endswith(".json") or nom < CUTOFF_ORDRES or nom in traites():
                    continue
                try:
                    cmd = json.loads(telecharger("ordres/" + nom))
                except Exception as e:
                    log("ordre illisible %s : %s" % (nom, e))
                    marquer(nom)
                    continue
                log("ordre recu : %s" % nom)
                ok, texte = executer(cmd)
                res = {"ordre": nom, "commande": cmd.get("commande"), "ok": ok, "date": time.strftime("%Y-%m-%d %H:%M:%S"), "sortie": texte[-6000:]}
                publier("resultats/" + nom, json.dumps(res, ensure_ascii=False, indent=2), "resultat " + nom)
                marquer(nom)
                log("ordre traite : %s ok=%s" % (nom, ok))
            n += 1
            if n % 6 == 0:
                watchdog()
        except Exception as e:
            log("boucle : %s" % e)
        time.sleep(8)


def battre():
    try:
        HEART.write_text(json.dumps({"version": VERSION, "pid": os.getpid(), "heure": time.strftime("%Y-%m-%d %H:%M:%S")}), encoding="utf-8")
    except Exception:
        pass


if __name__ == "__main__":
    if "--check" in sys.argv:
        print(VERSION + " check ok")
        sys.exit(0)
    boucle()
