# Fonctionnement et réglages

## Déroulé

```mermaid
sequenceDiagram
    actor Toi
    participant Outil
    participant Discord
    participant Claude
    Toi->>Outil: 1er appui
    Outil->>Claude: premier plan + champ de message
    Outil->>Discord: F9 enfoncée (muet)
    Outil->>Claude: Ctrl+D (début de la dictée)
    Toi->>Claude: parole
    Toi->>Outil: 2e appui
    Outil->>Claude: Ctrl+D (fin de la dictée), 0,35 s après
    Outil->>Discord: F9 relâchée 0,6 s après le 2e appui
    Claude-->>Outil: le texte apparaît, puis reste stable 0,4 s
    Outil->>Claude: Entrée
```

## Un seul fichier, deux langages

`DicteeClaude.cmd` est à la fois un script Windows et un programme C#. Le script compile le C# avec `csc.exe`, le
compilateur fourni avec Windows, place le résultat dans `%LOCALAPPDATA%\DicteeClaude` et le lance.

Le fichier doit garder ses fins de ligne Windows (CRLF) et être en UTF-8 **sans BOM**.

## Organisation du code

| Classe | Rôle |
| --- | --- |
| `Reglages` | Délais, touche Discord, liste des jeux |
| `Appli` | Icône, menu, pause pendant les jeux |
| `Ecoute` | Réception du bouton ou de la touche |
| `FenetreChoix` | Fenêtre de choix du bouton |
| `Dictee` | Enchaînement complet d'une dictée |
| `Fenetre` | Mise au premier plan de Claude |
| `Champ` | Lecture du champ de message |
| `Micros` | Vérifie que le micro n'est pas coupé |
| `Journal` | Journal technique |
| `Win` | Appels à Windows |

## Choix techniques

- **Souris écoutée, jamais interceptée** (Raw Input). Le bouton garde donc aussi sa fonction habituelle.
- **Clavier : raccourci global standard** (`RegisterHotKey`). Les autres touches ne sont jamais vues.
- **Champ lu par l'API d'accessibilité** (UI Automation), pour n'envoyer que lorsque le texte est arrivé.
- **Pas de coupure du micro par Windows.** Sur un micro, couper la session d'une application coupe tout le micro,
  Claude compris. D'où le passage par le raccourci de Discord.

## Modifier les réglages

Ouvre `DicteeClaude.cmd` dans un éditeur de texte, modifie la classe `Reglages`, enregistre, puis double-clique sur le fichier.

| Réglage | Effet | Défaut |
| --- | --- | --- |
| `StableMs` | Temps sans changement avant l'envoi. Augmente-le si des messages partent incomplets | 400 |
| `AttenteMaxMs` | Attente maximale du texte | 8000 |
| `DureeMaxMs` | Arrêt de sécurité ; le texte n'est alors pas envoyé | 600000 (10 min) |
| `MuetVk`, `MuetScan` | Touche maintenue pour Discord | F9 |
| `StableMaxMs` | Même chose quand la transcription est lente | 1200 |
| `FinPhraseMs` | Temps d'écoute après le 2e appui. Augmente-le si ton dernier mot est coupé | 350 |
| `MuetApresMs` | Temps où tu restes ensuite muet dans Discord. Augmente-le si on entend la fin de tes phrases | 250 |
| `Jeux` | Programmes qui mettent l'outil en pause, sans `.exe` | voir le code |
