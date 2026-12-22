# Galaadh Pet · Pico

Pico est un petit renard pour macOS qui réagit à l’activité locale de T3 Code. Son panneau reste au-dessus des fenêtres sans prendre le focus.

## Essayer

Sur un Mac avec les outils de développement Apple et Swift 5.7 ou plus récent, lance ces commandes depuis le dépôt.

```sh
./test.sh
./build.sh
open ".build/Galaadh Pet.app"
```

## Lire l’activité

- **La bulle** compte les fils et les workflows qui demandent une intervention. Deux questions dans le même fil donnent un seul point au compteur. Au-delà de 99, la bulle affiche « 99+ ». La barre des menus garde le nombre exact, même si Pico est masqué.
- **Un clic sur Pico** ouvre les compteurs. « Afficher les titres » montre les fils et les workflows classés par état, avec la machine et l’heure. Les éléments les plus récents arrivent en premier dans chaque groupe. La flèche à droite d’un fil local ouvre celui-ci dans T3 Code. Les workflows se consultent dans Workflows. « Masquer les titres » revient aux compteurs. La fermeture du panneau remasque les titres.
- **Glisse Pico** pour le déplacer. Un clic droit ou l’icône dans la barre des menus donne accès à l’activité, aux commandes pour masquer ou replacer Pico, à la démo et au bouton pour quitter. Aucun démarrage automatique.

| Groupe | Que compte Pico ? |
| --- | --- |
| À toi | Les demandes de saisie ou d’autorisation en attente dans T3 et les questions de workflow ouvertes. Les réponses se font dans T3. |
| En cours | Les tâches en préparation, au démarrage ou en cours d’exécution. |
| En attente | Les tâches en file, en pause ou en attente sans demande explicite. |
| Terminé et Échec | Les derniers résultats des 24 dernières heures. |

Quand un fil attend deux sous-agents, Pico continue à taper. Le panneau affiche un seul fil « En attente » avec la mention « 2 sous-agents actifs », même si le dernier tour du fil est déjà terminé. Quand le dernier sous-agent finit, Pico reprend l’état du fil. Seule une demande explicite ajoute un point à la bulle.

Pico suit la dernière exécution de chaque fil non archivé et non supprimé, ainsi que ses sous-agents encore actifs, y compris ceux des tours précédents. Les fils internes de sous-agents et d’étapes de workflow apparaissent sur une ligne séparée uniquement s’ils demandent eux-mêmes une réponse. Une question écrite dans un message ordinaire reste invisible pour Pico.

## Essayer la démo

Sélectionne « Voir les animations » pour faire défiler les expressions toutes les trois secondes. Clique sur Pico pour figer un exemple fictif avec deux réponses attendues. Referme le panneau pour reprendre la démo. « Revenir à T3 » rétablit l’activité réelle.

Pour démarrer directement en démo sans ouvrir la base de T3, utilise cette commande.

```sh
open -n ".build/Galaadh Pet.app" --args --demo
```

| Ce que fait Pico | Signification |
| --- | --- |
| Il respire doucement, les yeux fermés, et remue une oreille. | Au repos |
| Il tape des deux pattes sur son ordinateur et s’arrête pour lire. | Un fil ou un workflow travaille |
| Il penche la tête et fait un signe de la patte. | Une réponse est attendue |
| Il fait deux bonds, lève les pattes et agite la queue. | Une tâche vient de se terminer |
| Il sursaute, baisse les oreilles et secoue la tête. | Une tâche vient d’échouer |
| Il cherche du regard pendant que trois points s’animent. | Données locales indisponibles |

Les mouvements se dessinent en temps réel et respectent le réglage macOS de réduction des animations. Masquer le panneau suspend le rafraîchissement de l’animation. Pour exporter un aperçu des six animations après compilation, lance `.build/artwork .build/Pico.gif`.

## Données et limites

Toutes les trois secondes, Pico interroge `~/.t3/userdata/statev2.sqlite` en lecture seule. Par défaut, la requête ne sélectionne aucun titre et SQLite en refuse la lecture. Seul « Afficher les titres » autorise temporairement les deux colonnes de titres. Ce mode utilise aussi l’identifiant local de l’environnement pour former les liens des fils. Le panneau écarte les lectures périmées après un changement de visibilité. Pico ne stocke aucun titre sur disque et ne consulte jamais les messages, le texte des questions ou les résultats. Les titres eux-mêmes peuvent contenir des informations sensibles.

Seule la source « Mac » est active. Aucun accès réseau, clé d’API ou accès à l’écran. La démo utilise des données fictives. Pour ajouter une machine plus tard, une autre implémentation de `ActivitySource` devra fournir des éléments datés par état et respecter le choix de confidentialité. Le regroupement distingue une machine indisponible d’une machine sans activité.

Le schéma interne de T3 peut changer. Un état indisponible donne les points de suspension. Les compteurs reflètent le dernier état enregistré tant que la base reste lisible. Après la fermeture de T3, cet état peut être ancien ou indisponible si SQLite a supprimé ses fichiers temporaires `-wal` et `-shm`. Pico réessaie à la prochaine lecture. Les réactions de fin dépendent des variations des compteurs entre deux lectures. Deux changements simultanés peuvent donc se compenser, et réafficher un fil peut donner lieu à une réaction.

Pour vérifier la lecture locale sans afficher le renard, exécute `".build/Galaadh Pet.app/Contents/MacOS/Pico" --status`. Le script de compilation signe l’application localement et produit aussi `.build/fox.png`, un aperçu dessiné avec des états fictifs.
