# Contribuer

Les tickets et les propositions de modification sont les bienvenus.

## Signaler un problème

Dans l'outil, clique sur **Aide > Copier le diagnostic**, colle-le dans le ticket et ajoute ton modèle de souris.
Il ne contient jamais le texte dicté.

## Proposer une modification

- Reste en **C# 5** : c'est la version du compilateur fourni avec Windows (pas de `$"..."`, `?.` ni `out var`).
- Garde les fins de ligne CRLF et l'UTF-8 sans BOM.
- N'ajoute ni dépendance à installer, ni interception globale de la souris ou du clavier.
- N'écris jamais le contenu dicté ni le nom des conversations dans le journal.
- Complète `CHANGELOG.md`.

À chaque envoi, GitHub Actions compile le fichier sur Windows et vérifie que l'outil démarre.

## Test manuel avant publication

- [ ] Lancement : la page Démarrer s'ouvre et tous les points sont verts
- [ ] Page Tester : les quatre tests aboutissent
- [ ] Dictée depuis une autre fenêtre : Claude passe devant et le message part en entier
- [ ] Discord : muet pendant la dictée, micro rétabli ensuite
- [ ] Un jeu de la liste est lancé : l'icône indique « en pause »
