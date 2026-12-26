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
2. **Double-clique sur `DicteeClaude.cmd`.** Une fenêtre noire s'ouvre puis se ferme : c'est normal.
   Windows peut afficher un avertissement, car le fichier n'est pas signé. Son code est lisible dans le Bloc-notes.
3. **Suis la page « Démarrer »** qui s'ouvre. Elle vérifie chaque point et indique en rouge ce qui bloque.
4. **Clique sur « Faire un essai »** pour tout tester sans rien envoyer.

![Page Démarrer : la liste de vérification](docs/images/demarrer.png)

Pour les cas particuliers : [souris Logitech](docs/souris-logitech.md) et [Discord](docs/discord.md).

## La fenêtre

Clique sur l'icône verte près de l'horloge (parfois cachée derrière la flèche **^**) pour l'ouvrir.
La fermer n'arrête pas l'outil : pour cela, clic droit sur l'icône, puis **Quitter**.

| Page | À quoi elle sert |
| --- | --- |
| **Démarrer** | Vérifie les prérequis en direct : Claude, micro, bouton, Discord, jeux |
| **Tester** | Teste séparément le bouton, le micro, la coupure Discord et la dictée complète, sans envoi |
| **Réglages** | Bouton, touche Discord, pause pendant les jeux, délais, lancement au démarrage |
| **Aide** | Réponses aux problèmes courants et diagnostic à copier |

![Page Tester](docs/images/tester.png)

Boutons acceptés : latéral avant, latéral arrière, clic molette, `F1` à `F24`, `Pause`, `Arrêt défil`, `Inser` et touches multimédias.

## Jeux et anti-triche

L'outil ne lit pas la mémoire des jeux et ne modifie pas leurs fichiers. Il simule toutefois des touches, ce qu'un
anti-triche peut mal interpréter. Il se met donc **en pause complète** dès qu'un jeu ou un anti-triche de sa liste tourne
(CS2, Valorant, League of Legends, Deadlock, Roblox, Overwatch, FACEIT, Easy Anti-Cheat, BattlEye).

Cette pause se désactive dans **Réglages**, à tes risques : un anti-triche pourrait alors sanctionner ton compte.

**Aucune garantie n'est possible**, même avec la pause. Pour un jeu en ligne absent de la liste, ajoute-le dans
**Réglages** ou quitte l'outil avant de jouer.

## Limites connues

- Windows ne permet pas de couper le micro pour une seule application. Seul Discord est géré, avec son propre raccourci.
- Le vocal intégré aux jeux n'est pas coupé : règle-le sur « appuyer pour parler ».
- Le message part dans la conversation ouverte dans Claude à ce moment-là.
- Une mise à jour de Claude Desktop peut casser l'outil.
- Testé sur un seul PC (Windows 64 bits, Logitech G502 X PLUS, Claude Desktop 20.3155.1).

## Confidentialité

L'outil n'envoie rien sur Internet et n'enregistre pas le son : c'est Claude qui transcrit. Le test du micro mesure
seulement le volume. Il tient un journal local
des étapes techniques (`%LOCALAPPDATA%\DicteeClaude\journal.txt`), avec la longueur du texte mais jamais son contenu.

## Désinstallation

1. Dans **Réglages**, décoche **Lancer au démarrage de Windows**. Puis clic droit sur l'icône, **Quitter**.
2. Supprime le dossier `%LOCALAPPDATA%\DicteeClaude`.
3. Facultatif : supprime la clé de registre `HKEY_CURRENT_USER\Software\DicteeClaude`.

## Documentation

- [Configurer une souris Logitech](docs/souris-logitech.md)
- [Relier Discord](docs/discord.md)
- [Dépannage](docs/depannage.md)
- [Fonctionnement et réglages](docs/fonctionnement.md)
- [Contribuer](CONTRIBUTING.md) · [Historique](CHANGELOG.md) · [Licence MIT](LICENSE)
