# Agent global de l'usine — v6.1

## Rôle
L'agent global tourne sur le PC Windows de Lucas (C:\IA_SOCIAL) et sert de chef d'orchestre :
- il récupère les ordres déposés dans le dépôt GitHub lucasdefachelledewilde-debug/usine-commandes (ordres/*.json) ;
- il exécute la commande demandée localement ;
- il dépose le résultat dans resultats/<même-nom>.json avec ordre, commande, ok, date, sortie ;
- il tient à jour heartbeat.json, agent.log et peut lancer des travaux longs sans bloquer la boucle.

## Installation sur le PC
- Code : C:\IA_SOCIAL\agent\agent.py (copie de agent_v6.py).
- Interpréteur : C:\IA_SOCIAL\venv-usine\Scripts\python.exe (ou pythonw.exe pour la tâche de veille).
- Tâches planifiées :
  - UsineAgentVeille : toutes les 5 minutes, relance l'agent s'il n'est plus actif ;
  - UsineAgentDistant : démarrage à l'ouverture de session ;
  - UsineVideoLocale : usine de production ;
  - UsineTunnelInstagram : tunnel cloudflared pour Instagram ;
  - UsineAgentGlobal : prévue, peut être créée avec privilèges élevés si disponible.
- Verrou : mutex Windows UsineAgentGlobalV6 — une seule instance peut tourner. Un second lancement sort immédiatement avec agent-6 deja actif.

## Commandes disponibles
Toutes les commandes s'envoient sous la forme {"commande":"...", "arguments":[...]} dans un fichier JSON sous ordres/.

- ping : présence, version, charge GPU, état de l'usine et du jeu actif.
- statut : version, PID, heure, espace disque libre, état des tâches planifiées.
- etat : état de l'usine via python -m usine --config ... etat.
- publication-etat : état des publications.
- produire <compte> : lance une production (FeruHistoire ou LaboMental).
- mode <auto|...> : change le mode de priorité.
- pause / reprendre : arrête ou relance l'usine.
- priorite : applique la règle de priorité et renvoie l'occupation.
- cli [...] : commande python -m usine avec arguments contrôlés.
- py "<code Python>" [timeout] : exécute du Python dans le venv de l'usine.
- ps "<script PowerShell>" [timeout] : exécute PowerShell sans profil.
- lancer [ [programme, ...options...] ] : lance un outil lourd autorisé en tâche de fond avec journal et métadonnées dans jobs/ (whitelist : ffmpeg, ffprobe, melt, blender, inkscape, gimp, krita, sox, magick, powershell, cmd).
- jobs : liste les 20 derniers travaux lancés.
- capture : capture l'écran courant dans C:\IA_SOCIAL\agent\ecrans\AAAA-MM-JJ-HHMMSS.png.
- --check en ligne de commande : contrôle rapide agent-6.1 check ok.

## Journaux et fichiers
- C:\IA_SOCIAL\agent\heartbeat.json : dernière preuve de vie (version, pid, heure).
- C:\IA_SOCIAL\agent\agent.log : journal rotaté à 5 Mo (agent.log.1).
- C:\IA_SOCIAL\agent\traites.json : ordres déjà traités.
- C:\IA_SOCIAL\agent\jobs\*.json et *.log : lancements en arrière-plan.
- C:\IA_SOCIAL\agent\ecrans\*.png : captures d'écran.

## Garde-fous
- Ne jamais écrire de mot de passe, jeton, code SMS ou secret dans les ordres, journaux ou résultats.
- Les sorties PC sont converties en ASCII sûr avant d'être publiées.
- Les modifications de source se font avec sauvegarde .bak-AAAA-MM-JJ-... et compilation compile() avant écriture.
- Ne pas lancer deux agents en parallèle ; le verrou et la tâche UsineAgentVeille empêchent les doublons.
- L'arrêt d'urgence se fait par la tâche UsineAgentVeille (désactiver) et/ou en arrêtant le processus agent, ou via ordre pause pour l'usine uniquement.

## Dépannage
- Si heartbeat.json n'évolue plus : attendre la prochaine exécution de UsineAgentVeille (5 min) ou exécuter manuellement schtasks /Run /TN UsineAgentVeille.
- Si un résultat est introuvable : vérifier agent.log, puis redéposer l'ordre sous un nouveau nom.
- Si la production échoue : lire la table runs de C:\IA_SOCIAL\data\usine.db et les dernières lignes de C:\IA_SOCIAL\logs\usine.log.
