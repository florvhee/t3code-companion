# T3 Code Companion

Pico le renard et Moka le chat réagissent à l’activité locale de [T3 Code](https://t3.codes/). La mascotte reste au-dessus des fenêtres sous macOS ou Debian 13 avec GNOME 48 sans prendre le focus.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/companion.png">
    <img src="docs/companion.gif" width="768" alt="Pico travaille, Moka demande une réponse, puis Pico fête la fin du travail">
  </picture>
</p>

Projet communautaire indépendant créé par [Galaadh](https://www.galaadh.com/). [English guide](README.md) · [Licence MIT](LICENSE)

## Installer sous Debian 13

Cette version expérimentale vise GNOME Shell 48 sous Wayland, sur PC Intel ou AMD (amd64) et ARM (arm64). Elle utilise les mêmes dessins et calculs de mouvement que le Mac. Pour suivre tes fils, installe [T3 Code pour Debian](https://t3.codes/docs/install) sur le même poste.

Depuis la racine du dépôt, sur la machine cible avec Docker, vérifie la version de GNOME puis construis et installe le paquet. La compilation lance les tests et inclut le moteur Swift dans le paquet. Sur un poste géré, vérifie d’abord que tu peux installer des extensions GNOME.

```sh
gnome-shell --version
docker build -f linux/Dockerfile --output type=local,dest=.build/debian .
sudo apt install ./.build/debian/t3code-companion_*_$(dpkg --print-architecture).deb
```

Déconnecte puis rouvre ta session pour que GNOME découvre Pico. Active **Pico** dans Extensions ou lance `gnome-extensions enable pico@florvhee.github.io`. Le paquet s’installe pour la machine et chaque utilisateur l’active à sa convenance.

- **Alt + clic** remplace Option + clic. Si le lanceur T3 est indisponible, Pico ouvre le panneau d’activité.
- L’icône du panneau supérieur permet de retrouver la mascotte masquée. **Quitter Pico** désactive l’extension. Réactive-la pour relancer Pico.
- GNOME réutilise les images de la boucle en cours et arrête l’animation quand Pico est masqué. Désactiver les animations du bureau garde une pose fixe par état. La lecture de SQLite s’effectue dans un processus séparé.
- Pour désinstaller, lance `gnome-extensions disable pico@florvhee.github.io` puis `sudo apt remove t3code-companion`.

## Essayer sur Mac

Sur macOS 13 ou plus récent, installe les outils de développement Apple avec `xcode-select --install` si nécessaire. Il faut Swift 5.7 ou plus récent. Pour suivre ton activité, lance T3 Code sur le même Mac.

```sh
git clone https://github.com/florvhee/t3code-companion.git
cd t3code-companion
./build.sh
```

Quitte d’abord toute copie de Pico ou de Galaadh Pet déjà ouverte, puis choisis un mode de démarrage.

- **Activité réelle** — Lance `open .build/Pico.app` pour suivre ton activité dans T3 Code.
- **Démo** — Lance `open .build/Pico.app --args --demo` pour essayer la mascotte avec des données fictives, sans lire la base de T3.

Si Pico est déjà ouvert, un clic droit puis « Voir les animations » permet de passer en démo. Pour garder l’application, quitte Pico depuis la barre des menus et glisse `.build/Pico.app` dans Applications. Le choix de mascotte et sa position sont conservés.

## Choisir une mascotte

Fais un clic droit sur la mascotte (ou Ctrl + clic) et sélectionne directement le portrait de **Pico** ou de **Moka**. Le menu de la barre des menus propose aussi le choix **Mascotte**. Les deux suivent les mêmes tâches. Le choix et la dernière position déposée sont mémorisés sur cet ordinateur. Si l’écran manque, la mascotte revient temporairement en bas à droite. Elle retrouve sa place à la reconnexion, sauf si tu l’as déplacée entre-temps.

- Clique sur une oreille, le museau ou la queue pour obtenir trois réactions différentes. Le clic ouvre toujours l’activité. Les demandes gardent leur bulle.
- Glisse la mascotte pour la soulever. Elle rebondit quand tu la poses. Le menu « Replacer en bas à droite » réinitialise la position.
- Pour retrouver une mascotte masquée, choisis « Afficher Pico » ou « Afficher Moka » depuis son icône dans la barre des menus.

## Les petits moments de la journée

Pico et Moka suivent l’heure locale. Après 90 secondes, puis toutes les trois à six minutes, la mascotte peut s’étirer, faire un clin d’œil ou jouer un geste lié à l’heure. Les demandes, les panneaux ouverts et les interactions ont priorité.

- De 6 h à midi, elle prend parfois un café. De midi à 14 h, elle peut croquer deux fois dans un sandwich, une fois par pause de midi tant que l’app reste ouverte. De 14 h à 18 h, elle prend le thé.
- À partir de 18 h, elle bâille plus souvent. De 22 h à 6 h, elle porte un bonnet de nuit au repos.
- Après au moins 25 minutes de travail continu observé, sous-agents compris, une fin réussie peut déclencher une danse après les deux bonds habituels. Elle attend que le dernier travail soit terminé.

<details>
<summary>Voir les petits moments de Pico et Moka</summary>

<p><img src="docs/moments.gif" width="540" alt="Café, sandwich, thé, bâillement et danse des deux mascottes"></p>

</details>

## Lire l’activité

- **La bulle** compte les fils et les workflows qui demandent une intervention. Deux questions dans le même fil donnent un seul point au compteur. Au-delà de 99, la bulle affiche « 99+ ». La barre des menus garde le nombre exact, même si Pico est masqué.
- **⌥ Option + clic** ramène T3 Code au premier plan sans changer de fil quand aucune réponse n’est attendue. Si un seul fil attend ta réponse, Pico l’ouvre directement. Il revérifie les demandes au clic, sans lire les titres. En cas de demandes sur plusieurs fils, de question de workflow, d’état illisible ou d’échec d’ouverture, le panneau d’activité s’affiche. Choisis « Afficher les titres » pour sélectionner un fil. En démo, le raccourci reste dans la démo.
- **Un clic sur Pico** ouvre les compteurs. « Afficher les titres » montre les fils et les workflows classés par état, avec l’heure ou le temps écoulé. Les éléments les plus récents arrivent en premier dans chaque groupe. La flèche à droite d’un fil local ouvre celui-ci dans T3 Code. Les workflows se consultent dans Workflows. « Masquer les titres » revient aux compteurs. La fermeture du panneau remasque les titres.
- **À toi** donne l’âge de la plus ancienne demande ouverte. Le détail donne la durée par fil ou workflow depuis la première demande encore ouverte. Une attente technique garde son propre groupe.
- **Nouveau** signale un résultat terminé ou en échec depuis la dernière consultation du panneau, dans la fenêtre des 24 dernières heures. Le dernier sous-agent peut finir après son fil. Sa fin compte aussi. À la fermeture du panneau, même avec les titres masqués, la dernière lecture réussie sert de repère. La démo ne le modifie pas.
- La barre des menus permet de masquer la mascotte, de voir l’activité ou de quitter. Sur Mac, aucun démarrage automatique. GNOME charge l’extension activée à l’ouverture de session.

| Groupe | Que compte Pico ? |
| --- | --- |
| À toi | Les demandes de saisie ou d’autorisation en attente dans T3 et les questions de workflow ouvertes. Les réponses se font dans T3. |
| En cours | Les tâches en préparation, au démarrage ou en cours d’exécution. |
| En attente | Les tâches en file, en pause ou en attente sans demande explicite. |
| Terminé et Échec | Les derniers résultats des 24 dernières heures. |

Quand un fil attend deux sous-agents, Pico continue à taper. Le panneau affiche un seul fil « En attente » avec la mention « 2 sous-agents actifs », même si le dernier tour du fil est déjà terminé. Quand le dernier sous-agent finit, Pico reprend l’état du fil. Seule une demande explicite ajoute un point à la bulle.

Pico suit la dernière exécution de chaque fil non archivé et non supprimé, ainsi que ses sous-agents encore actifs, y compris ceux des tours précédents. Les fils internes de sous-agents et d’étapes de workflow apparaissent sur une ligne séparée uniquement s’ils demandent eux-mêmes une réponse. Une question écrite dans un message ordinaire reste invisible pour Pico.

## Essayer la démo

Sélectionne « Voir les animations » pour faire défiler les six expressions puis l’étirement, le café, le sandwich, le thé, le bâillement en bonnet et la danse, même en pleine journée. Clique sur Pico pour figer un exemple fictif avec deux réponses attendues. Referme le panneau pour reprendre la démo. « Revenir à T3 » rétablit l’activité réelle.

| Ce que fait Pico | Signification |
| --- | --- |
| Il respire doucement, les yeux fermés, et remue une oreille. | Au repos |
| Il tape des deux pattes sur son ordinateur et s’arrête pour lire. | Un fil ou un workflow travaille |
| Il penche la tête et fait un signe de la patte. | Une réponse est attendue |
| Il fait deux bonds, lève les pattes et agite la queue. | Une tâche vient de se terminer |
| Il sursaute, baisse les oreilles et secoue la tête. | Une tâche vient d’échouer |
| Il cherche du regard pendant que trois points s’animent. | Données locales indisponibles |

Sur Mac, Core Animation lit une boucle de quatre secondes préparée en arrière-plan pour l’état affiché. La cadence est de 24 images par seconde en activité et 12 au repos. Les transitions et les gestes courts sont dessinés à la demande. Masquer la mascotte arrête la boucle. Le réglage macOS de réduction des animations fixe chaque état et désactive les gestes. Pour exporter un aperçu des six animations après compilation, lance `.build/artwork .build/Pico.gif`.

## Données et limites

Toutes les trois secondes, Pico interroge `~/.t3/userdata/statev2.sqlite` en lecture seule. Par défaut, la requête ne sélectionne aucun titre et SQLite en refuse la lecture. Seul « Afficher les titres » autorise temporairement les deux colonnes de titres. Ce mode utilise aussi l’identifiant local de l’environnement pour former les liens des fils. Le panneau écarte les lectures périmées après un changement de visibilité. Les préférences locales gardent le choix de mascotte, sa position et l’heure de la dernière consultation. GNOME mémorise aussi le masquage de la mascotte. Pico ne stocke aucun titre sur disque et n’utilise, n’affiche et n’enregistre jamais les messages, le texte des questions ou les résultats. Les titres eux-mêmes peuvent contenir des informations sensibles.

Aucun accès réseau, clé d’API ou accès à l’écran. La démo utilise des données fictives.

### Plusieurs machines

Si l’application T3 Code affiche les fils de tes autres machines, Pico les compte aussi, sans réglage. Il lit la copie que l’application enregistre sur cette machine, dans son dossier `t3code-v2/IndexedDB`, sans la verrouiller ni la modifier, et ne contacte jamais les autres machines. T3 Code doit rester ouvert pour que cette copie soit à jour.

T3 n’enregistre pas les pertes de connexion. Quand une machine a des fils en cours mais aucune mise à jour depuis 30 minutes, Pico l’affiche comme « Indisponible » et ne compte plus ce travail. Pour un serveur toujours allumé, qui ne se met pas en veille comme un portable, la limite est de 2 heures. T3 enregistre le type de chaque machine et sa disponibilité, donc rien n’est à régler. Une seule commande plus longue que la limite peut donner le même résultat, jusqu’à l’étape suivante. Les demandes en attente restent visibles jusqu’à ce que T3 les retire. Les workflows des autres machines ne sont pas inclus.

Cette copie contient aussi des titres et des extraits de messages. Pico charge le fichier en mémoire, ne décode que les champs d’état et ignore le reste. Les titres des autres machines restent masqués, même avec « Afficher les titres ». Si une mise à jour de T3 change ce format, Pico revient à cette machine seule.

Le schéma interne de T3 peut changer. Un état indisponible donne les points de suspension. Les compteurs reflètent le dernier état enregistré tant que la base reste lisible. Après la fermeture de T3, cet état peut être ancien ou indisponible si SQLite a supprimé ses fichiers temporaires `-wal` et `-shm`. Pico réessaie à la prochaine lecture. Les réactions de fin dépendent des variations des compteurs entre deux lectures. Deux changements simultanés peuvent donc se compenser, et réafficher un fil peut donner lieu à une réaction.

Pour tester avec des données fictives, lance `./test.sh`. Pour vérifier la lecture locale sans afficher le renard, exécute `.build/Pico.app/Contents/MacOS/Pico --status`. Le script de compilation signe l’application localement et produit aussi `.build/fox.png`, un aperçu dessiné avec des états fictifs.
