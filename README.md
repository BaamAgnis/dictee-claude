# Dictée Claude

Un bouton pour parler à Claude, depuis n'importe quelle fenêtre de Windows.

- **1er appui** : Claude Desktop passe au premier plan et la dictée démarre.
- **2e appui** : la dictée s'arrête et le message est envoyé.
- **Entre les deux** : ton micro peut être coupé dans Discord, sans l'être pour Claude.

Rien à installer : un seul fichier, compilé sur ton PC avec les outils déjà fournis par Windows.

> **English summary** – One-button dictation for Claude Desktop on Windows. First press focuses Claude and
> starts its built-in dictation (Ctrl+D); second press stops it and sends the message. Can hold Discord's
> "Push to Mute" key meanwhile. Single file, no install. Documentation is in French.

*Projet personnel, non affilié à Anthropic, Discord ou Logitech.*

## Prérequis

- Windows 10 ou 11, 64 bits
- [Claude Desktop](https://claude.com/download), à jour et connecté
- Un micro qui fonctionne avec le bouton micro de Claude
- Un bouton de souris ou une touche libre

## Installation

1. **Télécharge** le dépôt (**Code > Download ZIP**) et décompresse-le.
2. **Vérifie le raccourci de Claude** : clique dans le champ de message et fais `Ctrl+D`. La dictée doit démarrer,
   puis s'arrêter au deuxième `Ctrl+D`. Sinon, regarde le raccourci de dictée dans *Réglages > Desktop app*.
3. **Double-clique sur `DicteeClaude.cmd`.** Une fenêtre noire s'ouvre puis se ferme : c'est normal.
   Windows peut afficher un avertissement, car le fichier n'est pas signé. Son code est lisible dans le Bloc-notes.
4. **Choisis ton bouton** dans la fenêtre qui s'ouvre, puis clique sur **Utiliser**.
5. **Teste** : appuie, parle, appuie à nouveau.

Rien ne se passe quand tu appuies sur ton bouton à l'étape 4 ? Certaines souris le gardent pour elles :
voir [Configurer une souris Logitech](docs/souris-logitech.md).

Pour couper Discord pendant la dictée : voir [Relier Discord](docs/discord.md).

## Utilisation

L'outil n'a pas de fenêtre. Son icône est près de l'horloge, parfois cachée derrière la flèche **^**.
Un clic droit dessus permet de :

| Option | Effet |
| --- | --- |
| Choisir le bouton… | Change le bouton ou la touche |
| Couper Discord pendant la dictée (F9) | Maintient F9 pendant que tu parles |
| Lancer au démarrage de Windows | Évite de relancer le fichier à chaque fois |
| Quitter | Ferme l'outil |

Boutons acceptés : latéral avant, latéral arrière, clic molette, `F1` à `F24`, `Pause`, `Arrêt défil`, `Inser` et touches multimédias.

## Jeux et anti-triche

L'outil ne lit pas la mémoire des jeux et ne modifie pas leurs fichiers. Il simule toutefois des touches, ce qu'un
anti-triche peut mal interpréter. Il se met donc **en pause complète** dès qu'un jeu ou un anti-triche de sa liste tourne
(CS2, Valorant, League of Legends, Deadlock, Roblox, Overwatch, FACEIT, Easy Anti-Cheat, BattlEye).

**Aucune garantie n'est possible.** Pour un jeu en ligne absent de la liste, quitte l'outil avant de jouer ou
[ajoute le jeu](docs/fonctionnement.md#modifier-les-réglages).

## Limites connues

- Windows ne permet pas de couper le micro pour une seule application. Seul Discord est géré, avec son propre raccourci.
- Le vocal intégré aux jeux n'est pas coupé : règle-le sur « appuyer pour parler ».
- Le message part dans la conversation ouverte dans Claude à ce moment-là.
- Une mise à jour de Claude Desktop peut casser l'outil.
- Testé sur un seul PC (Windows 64 bits, Logitech G502 X PLUS, Claude Desktop 20.3155.1).

## Confidentialité

L'outil n'envoie rien sur Internet et n'enregistre pas le son : c'est Claude qui transcrit. Il tient un journal local
des étapes techniques (`%LOCALAPPDATA%\DicteeClaude\journal.txt`), avec la longueur du texte mais jamais son contenu.

## Désinstallation

1. Clic droit sur l'icône : décoche **Lancer au démarrage de Windows**, puis **Quitter**.
2. Supprime le dossier `%LOCALAPPDATA%\DicteeClaude`.
3. Facultatif : supprime la clé de registre `HKEY_CURRENT_USER\Software\DicteeClaude`.

## Documentation

- [Configurer une souris Logitech](docs/souris-logitech.md)
- [Relier Discord](docs/discord.md)
- [Dépannage](docs/depannage.md)
- [Fonctionnement et réglages](docs/fonctionnement.md)
- [Contribuer](CONTRIBUTING.md) · [Historique](CHANGELOG.md) · [Licence MIT](LICENSE)
