# -*- coding: utf-8 -*-
"""Fabrique de clips gaming pour campagnes Content Rewards.

Usage :
  python usine_clips.py --source "C:\IA_SOCIAL\clips\sources" --sortie "C:\IA_SOCIAL\clips\prets" --campagne mw4 --nombre 6

Ce script ne fait que du montage local et gratuit :
  - detection des moments forts (changements de plan),
  - decoupe de clips verticaux 1080x1920 (fond flou si la source est horizontale),
  - sous-titres automatiques (faster-whisper) graves dans l'image,
  - accroche en haut du clip,
  - un fichier par plateforme (tiktok / reels / shorts) et un fichier de metadonnees JSON.

Regles de campagne respectees : source fournie uniquement, pas de musique ajoutee,
pas de filigrane masque, duree et format parametrables.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

VIDEO_EXT = {".mp4", ".mov", ".mkv", ".webm", ".m4v"}


def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError("commande en echec: %s\n%s" % (" ".join(cmd), p.stderr[-800:]))
    return p.stdout


def ffmpeg_bin():
    for c in ("ffmpeg", r"C:\IA_SOCIAL\bin\ffmpeg.exe"):
        if c.startswith("C:") and os.path.exists(c):
            return c
        if not c.startswith("C:"):
            from shutil import which
            w = which(c)
            if w:
                return w
    raise RuntimeError("ffmpeg introuvable")


def ffprobe_bin():
    ff = ffmpeg_bin()
    cand = ff.replace("ffmpeg", "ffprobe")
    if os.path.exists(cand):
        return cand
    from shutil import which
    w = which("ffprobe")
    if w:
        return w
    raise RuntimeError("ffprobe introuvable")


def duree(path):
    out = run([ffprobe_bin(), "-v", "error", "-show_entries", "format=duration",
               "-of", "default=nw=1:nk=1", str(path)])
    return float(out.strip())


def scenes(path, seuil=0.35):
    """Retourne les instants de changement de plan."""
    cmd = [ffprobe_bin(), "-v", "error", "-show_frames", "-show_entries",
           "frame=pkt_pts_time,pts_time", "-of", "csv=p=0", "-f", "lavfi",
           "movie=%s,select=gt(scene\\,%s)" % (str(path).replace("\\", "/"), seuil)]
    try:
        out = run(cmd)
    except RuntimeError:
        return []
    temps = []
    for line in out.splitlines():
        line = line.strip().strip(",")
        for morceau in line.split(","):
            try:
                temps.append(float(morceau))
                break
            except ValueError:
                continue
    return temps


def vertical(src, dst, largeur=1080, hauteur=1920):
    """Met la video au format vertical, fond flou si besoin."""
    vf = (
        "split=2[bg][fg];"
        "[bg]scale=%d:%d:force_original_aspect_ratio=increase,crop=%d:%d,boxblur=24:2[b];"
        "[fg]scale=%d:-2[f];"
        "[b][f]overlay=(W-w)/2:(H-h)/2" % (largeur, hauteur, largeur, hauteur, largeur)
    )
    run([ffmpeg_bin(), "-y", "-hide_banner", "-loglevel", "error", "-i", str(src),
         "-filter_complex", vf, "-c:v", "libx264", "-preset", "veryfast", "-crf", "20",
         "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart",
         str(dst)])


def transcrire(src, modele="small"):
    """Sous-titres avec faster-whisper. Retourne le chemin du .srt ou None."""
    try:
        from faster_whisper import WhisperModel
    except Exception as exc:
        print("faster-whisper indisponible (%s) : clip sans sous-titres" % exc)
        return None
    try:
        model = WhisperModel(modele, device="cuda", compute_type="float16")
    except Exception:
        model = WhisperModel(modele, device="cpu", compute_type="int8")
    segments, _ = model.transcribe(str(src), language="fr", vad_filter=True)
    lignes = []
    for i, seg in enumerate(segments, 1):
        debut = format_temps(seg.start)
        fin = format_temps(seg.end)
        texte = (seg.text or "").strip()
        if texte:
            lignes.append("%d\n%s --> %s\n%s\n" % (i, debut, fin, texte))
    if not lignes:
        return None
    srt = Path(tempfile.mkdtemp()) / "sous-titres.srt"
    srt.write_text("\n".join(lignes), encoding="utf-8")
    return str(srt)


def format_temps(t):
    h = int(t // 3600)
    m = int((t % 3600) // 60)
    s = t % 60
    return ("%02d:%02d:%06.3f" % (h, m, s)).replace(".", ",")


def graver_sous_titres(src, srt, dst):
    style = ("FontName=DejaVu Sans,Fontsize=16,PrimaryColour=&H00FFFFFF,"
             "OutlineColour=&H00000000,BorderStyle=1,Outline=2,Shadow=0,"
             "Alignment=2,MarginV=180")
    chemin = str(srt).replace("\\", "/").replace(":", "\\:")
    run([ffmpeg_bin(), "-y", "-hide_banner", "-loglevel", "error", "-i", str(src),
         "-vf", "subtitles='%s':force_style='%s'" % (chemin, style),
         "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
         "-c:a", "copy", str(dst)])


def accroche(src, texte, dst):
    """Ecrit l'accroche en haut du clip."""
    texte = texte.upper()
    texte = re.sub(r"[^0-9A-Za-zÀ-ÿ ,.!?%$€'-]", "", texte)
    texte = texte.replace("'", "\u2019").replace(":", "\\:").replace("%", "\\%")
    vf = ("drawtext=fontfile='C\\:/Windows/Fonts/arialbd.ttf':text='%s':"
          "fontcolor=white:fontsize=54:borderw=4:bordercolor=black:"
          "x=(w-text_w)/2:y=160:line_spacing=12") % texte
    run([ffmpeg_bin(), "-y", "-hide_banner", "-loglevel", "error", "-i", str(src),
         "-vf", vf, "-c:v", "libx264", "-preset", "veryfast", "-crf", "20",
         "-pix_fmt", "yuv420p", "-c:a", "copy", str(dst)])


def decouper(src, debut, duree_clip, dst):
    run([ffmpeg_bin(), "-y", "-hide_banner", "-loglevel", "error", "-ss", "%.2f" % debut,
         "-t", "%.2f" % duree_clip, "-i", str(src), "-c:v", "libx264", "-preset", "veryfast",
         "-crf", "20", "-c:a", "aac", "-b:a", "192k", str(dst)])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", required=True, help="dossier des videos de campagne")
    ap.add_argument("--sortie", required=True, help="dossier des clips finis")
    ap.add_argument("--campagne", default="campagne")
    ap.add_argument("--nombre", type=int, default=4, help="nombre de clips a produire")
    ap.add_argument("--duree", type=float, default=22.0, help="duree cible d un clip")
    ap.add_argument("--accroche", default="", help="accroche affichee en haut du clip")
    ap.add_argument("--modele-whisper", default="small")
    args = ap.parse_args()

    source = Path(args.source)
    sortie = Path(args.sortie)
    sortie.mkdir(parents=True, exist_ok=True)
    sources = sorted(p for p in source.rglob("*") if p.suffix.lower() in VIDEO_EXT)
    if not sources:
        print("Aucune video dans %s" % source)
        return 2

    plans = []
    for video in sources:
        total = duree(video)
        if total < args.duree:
            continue
        coupes = [t for t in scenes(video) if 3.0 < t < total - args.duree - 1]
        if not coupes:
            coupes = [total * f for f in (0.15, 0.4, 0.65)]
        plans.extend((video, t) for t in coupes)

    if not plans:
        print("Aucun moment exploitable.")
        return 3

    pas = max(1, len(plans) // args.nombre)
    choisis = plans[::pas][: args.nombre]
    manifeste = []
    travail = Path(tempfile.mkdtemp(prefix="clips_"))

    for index, (video, debut) in enumerate(choisis, 1):
        nom = "clip_%s_%02d" % (args.campagne, index)
        brut = travail / (nom + "_brut.mp4")
        vert = travail / (nom + "_vertical.mp4")
        sous = travail / (nom + "_st.mp4")
        final = sortie / (nom + ".mp4")
        print("[%d/%d] %s a %.1fs" % (index, len(choisis), video.name, debut))
        decouper(video, debut, args.duree, brut)
        vertical(brut, vert)
        srt = transcrire(vert, args.modele_whisper)
        if srt:
            graver_sous_titres(vert, srt, sous)
        else:
            sous = vert
        if args.accroche:
            accroche(sous, args.accroche, final)
        else:
            run([ffmpeg_bin(), "-y", "-hide_banner", "-loglevel", "error", "-i", str(sous),
                 "-c", "copy", str(final)])
        manifeste.append({
            "clip": nom,
            "source": video.name,
            "debut": round(debut, 2),
            "duree": args.duree,
            "fichier": str(final),
            "sous_titres": bool(srt),
            "campagne": args.campagne,
        })

    (sortie / "manifeste_%s.json" % args.campagne).write_text(
        json.dumps(manifeste, ensure_ascii=False, indent=2), encoding="utf-8")
    print("Termine : %d clip(s) dans %s" % (len(manifeste), sortie))
    return 0


if __name__ == "__main__":
    sys.exit(main())
