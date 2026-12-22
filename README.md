# Galaadh Pet · Pico

Pico est un petit renard pour macOS qui réagit à l’activité locale de T3 Code. Son panneau reste au-dessus des fenêtres sans prendre le focus.

## Essayer

Sur un Mac avec les outils de développement Apple et Swift 5.7 ou plus récent, lance ces commandes depuis le dépôt.

```sh
./test.sh
./build.sh
open ".build/Galaadh Pet.app"
```

Glisse Pico pour le déplacer. Un clic droit sur le renard ou un clic sur son icône dans la barre des menus permet de le masquer, de le replacer, de tester ses six expressions ou de quitter. Le réglage macOS de réduction des animations est respecté. Aucun démarrage automatique.

Pour essayer les expressions sans ouvrir la base de T3, démarre une nouvelle instance en mode démo.

```sh
open -n ".build/Galaadh Pet.app" --args --demo
```

| Expression | Signification |
| --- | --- |
| Yeux fermés | Au repos |
| Ordinateur | Un fil ou un workflow travaille |
| Point d’interrogation | Une demande T3 ou une décision de workflow attend une réponse |
| Étoile | Une tâche vient de se terminer |
| Point d’exclamation | Une tâche vient d’échouer |
| Points de suspension | Données locales indisponibles |

## Données et limites

Toutes les trois secondes, Pico ouvre `~/.t3/userdata/statev2.sqlite` en lecture seule. La requête renvoie des compteurs. Une liste de colonnes autorise seulement les identifiants nécessaires aux jointures, l’ordre des exécutions, les statuts, le type d’étape et les marqueurs de résolution, d’archivage ou de suppression. Les tests vérifient que SQLite refuse notamment les titres, le contenu des requêtes et les messages. Pico n’utilise ni réseau, ni clé d’API, ni accès à l’écran. Le mode démo suspend les nouvelles lectures.

Le schéma interne de T3 peut changer. Un état indisponible donne les points de suspension. Les compteurs reflètent le dernier état enregistré tant que la base reste lisible. Après la fermeture de T3, cet état peut être ancien ou indisponible si SQLite a supprimé ses fichiers temporaires `-wal` et `-shm`. Pico réessaie à la prochaine lecture. Seule la dernière exécution de chaque fil visible compte. Les réactions de fin dépendent des variations des compteurs entre deux lectures. Deux changements simultanés peuvent donc se compenser, et réafficher un fil peut donner lieu à une réaction.

Pour vérifier la lecture locale sans afficher le renard, exécute `".build/Galaadh Pet.app/Contents/MacOS/Pico" --status`. Le script de compilation signe l’application localement et produit aussi `.build/fox.png`, un aperçu dessiné avec des états fictifs.
