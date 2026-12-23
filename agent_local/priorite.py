# -*- coding: utf-8 -*-
"""Gestion de la priorite machine : jeu, montage client, usine."""
import json, os, subprocess, time, pathlib

BASE = pathlib.Path(r"C:\IA_SOCIAL\agent")
MODE = BASE / "mode.json"
JEUX = {"deltaforceclient.exe", "deltaforce.exe", "cod.exe", "modernwarfare.exe", "mw4.exe", "battlefield2042.exe", "bf1.exe", "bfv.exe", "valorant.exe", "valorant-win64-shipping.exe", "fortniteclient-win64-shipping.exe", "cs2.exe", "gta5.exe", "gtavlauncher.exe", "gta6.exe", "r5apex.exe", "steam.exe"}

def lire_mode():
    try:
        d = json.loads(MODE.read_text(encoding="utf-8"))
        return d.get("mode", "auto")
    except Exception:
        return "auto"

def ecrire_mode(mode, raison=""):
    BASE.mkdir(parents=True, exist_ok=True)
    MODE.write_text(json.dumps({"mode": mode, "raison": raison, "maj": time.time()},
                               ensure_ascii=False, indent=2), encoding="utf-8")

def gpu_charge():
    try:
        out = subprocess.run(["nvidia-smi", "--query-gpu=utilization.gpu",
                              "--format=csv,noheader,nounits"],
                             capture_output=True, text=True, timeout=10).stdout
        vals = [int(x) for x in out.split() if x.strip().isdigit()]
        return max(vals) if vals else 0
    except Exception:
        return 0

def jeu_actif():
    try:
        out = subprocess.run(["tasklist", "/FO", "CSV", "/NH"],
                             capture_output=True, text=True, timeout=15).stdout
        noms = {ligne.split(",")[0].strip('"').strip().lower() for ligne in out.splitlines() if ligne.strip()}
        return bool(noms & JEUX)
    except Exception:
        return False

def occupe():
    """Vrai seulement sur demande explicite ou jeu reellement lance.

    La charge GPU seule ne doit jamais mettre l'usine en pause : ComfyUI
    utilise le GPU pour produire les images de l'usine elle-meme.
    """
    m = lire_mode()
    if m in ("jeu", "montage"):
        return True
    return jeu_actif()

def arreter_usine():
    subprocess.run(["powershell", "-NoProfile", "-Command",
                    "Stop-ScheduledTask -TaskName 'UsineVideoLocale' -ErrorAction SilentlyContinue"],
                   capture_output=True, timeout=60)

def demarrer_usine():
    subprocess.run(["powershell", "-NoProfile", "-Command",
                    "Start-ScheduledTask -TaskName 'UsineVideoLocale' -ErrorAction SilentlyContinue"],
                   capture_output=True, timeout=60)

def etat_usine():
    try:
        out = subprocess.run(["powershell", "-NoProfile", "-Command",
                              "(Get-ScheduledTask -TaskName 'UsineVideoLocale').State"],
                             capture_output=True, text=True, timeout=30).stdout.strip()
        return out or "inconnu"
    except Exception:
        return "inconnu"

def appliquer():
    """Arrete ou relance l'usine selon la charge. Retourne (occupe, etat)."""
    o = occupe()
    if o:
        if etat_usine() == "Running":
            arreter_usine()
            return True, "usine mise en pause"
        return True, "usine deja en pause"
    if etat_usine() != "Running":
        demarrer_usine()
        return False, "usine relancee"
    return False, "usine active"
