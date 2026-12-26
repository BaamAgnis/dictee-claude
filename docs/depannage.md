# Dépannage

Ouvre la fenêtre de l'outil (icône verte près de l'horloge) :

1. **Démarrer** montre en rouge ce qui bloque.
2. **Tester** vérifie chaque élément séparément.
3. **Aide > Copier le diagnostic** prépare un résumé à envoyer à la personne qui t'aide.

| Symptôme | Cause probable | Solution |
| --- | --- | --- |
| Pas d'icône | L'outil est fermé | Double-clique sur `DicteeClaude.cmd` |
| « en pause : … » | Le programme indiqué tourne, parfois en arrière-plan (Roblox par exemple) | Quitte-le et attends 3 secondes, ou change l'option dans **Réglages** |
| Rien quand tu appuies | Le bouton n'arrive pas jusqu'à Windows | [Configurer la souris](souris-logitech.md) et vérifier que son logiciel est lancé |
| « Claude Desktop n'est pas ouvert » | Claude est fermé ou réduit près de l'horloge | Ouvre sa fenêtre |
| Dernier mot coupé | Tu appuies avant d'avoir fini | Augmente **Écoute après le 2e appui** dans **Réglages** |
| Aucun son au test du micro | Mauvais micro ou accès refusé | Paramètres Windows : Son > Entrée, puis Confidentialité > Microphone |
| « Champ introuvable » | Aucune conversation affichée | Ouvre une conversation et clique dans le champ |
| « Ton micro est coupé » | Micro coupé dans Windows ou sur le casque | Réactive-le |
| « Aucun texte reçu de la dictée » | La dictée n'a pas démarré ou n'a rien entendu | Teste `Ctrl+D` à la main dans Claude |
| « … déjà prise par un autre programme » | Un autre logiciel réserve cette touche | Choisis-en une autre |
| On t'entend dans Discord | Raccourci absent, ou paramètres restés ouverts | [Relier Discord](discord.md) |
| « La préparation a échoué » | La compilation n'a pas marché | Ouvre un ticket avec une capture de la fenêtre |

## Lire le journal

Fais `Windows + R` et colle :

```
%LOCALAPPDATA%\DicteeClaude\journal.txt
```

Une dictée réussie ressemble à ceci :

```
appui : touche F13
micro par défaut coupé : False
bulle : ● Dictée Claude
Ctrl+D (début) après 246 ms, champ : 0 caractères
appui : touche F13
Ctrl+D (fin)
bulle : Envoi...
champ : 16 caractères
micro Discord rétabli
envoyé 642 ms après le 2e appui
bulle : Envoyé
```

La première ligne manquante indique l'étape qui bloque.
