# Le plan de la goutte

**Une proposition, demandée par le propriétaire le 31 décembre 2026 (Q-190).** Il veut trois choses dans un seul plan : l'effet de goutte, à l'ouverture et à la fermeture,
dans tout le système ; les fenêtres qui se tiennent en groupe ; et une capsule « En cours » qui en montre plus. Rien n'est construit. Tant que le propriétaire n'a pas
choisi le moment, Q-163 vaut : c'est pour après la 1.0. Les règles restent celles du cahier ; le § 5 dit celles qu'il faudra changer.

Deux vidéos montrent l'habitude que le propriétaire aime, sur d'autres systèmes : des fenêtres qui se rejoignent comme deux gouttes, et une île en haut de l'écran. On en garde
**quoi**, jamais **comment**. La maquette « La goutte de Brume » montre notre forme.

## 1. L'idée

**La Brume se comporte comme de l'eau.** Ce qui s'ouvre se détache de l'endroit d'où il vient, comme une goutte ; ce qui se ferme y retourne ; ce qui va ensemble se touche et se
rejoint. Une seule matière, un seul geste, un seul moteur : la pousse (R-7.2) et le repli (R-4.3.1) deviennent la goutte.

## 2. Où elle se voit

| Endroit | S'ouvre | Se ferme |
|---|---|---|
| Une fenêtre lancée depuis le Dock | se détache de son icône | y retourne, réduite ou fermée |
| Un menu, un menu d'état, le menu d'une icône | coule de son titre ou de son icône | y remonte |
| Réglages rapides, Le Fil, José | coulent de leur élément dans la barre | y remontent |
| La Recherche et Apps, ouvertes au clavier | n'ont pas de source visible : elles se forment sur place | se défont sur place |
| Un dossier du Dock, Regard, un groupe d'Apps | sortent de l'icône | y rentrent |
| Une bannière | tombe de la barre | y remonte, ou rejoint Le Fil |
| La capsule « En cours » | tombe de son élément | y remonte |

Sans source visible, il n'y a pas de goutte, comme aujourd'hui (Q-54) : une fenêtre ouverte par une autre app apparaît en fondu.

## 3. Les fenêtres en groupe

Le socle existe : les fenêtres rangées ensemble (`docs/specs/tiling.md` TL29), leur bord commun (TL30) et les Plateaux.

- Deux fenêtres qu'on rapproche se rejoignent par un pont de Brume, puis partagent une hauteur et un bord. On les sépare en tirant sur l'une.
- Le groupe se réduit en une seule goutte et une seule vignette ; il revient entier.
- On peut garder un groupe, lui donner un nom et l'ouvrir d'un geste.

## 4. La capsule « En cours », élargie

La base existe (ADR-0074) : une copie, une minuterie ou un appel a son élément dans la barre, qui s'avance en capsule aux moments importants. On l'élargit au lieu
d'ajouter une île :

| Contenu | Ce qui existe déjà | Ce qu'on ajoute |
|---|---|---|
| Musique | Lecture en cours, dans Réglages rapides | La pochette et les commandes dans la goutte |
| La journée | Le point du jour, le calendrier, la météo | Le prochain rendez-vous, un peu avant l'heure |
| Minuteries | Q-92 | Pause et arrêt sans ouvrir de panneau ; une deuxième minuterie est une petite goutte à côté |
| Appels | Répondre et refuser (ADR-0103) | Le temps, le micro, raccrocher |
| Charge, casque, volume, luminosité | L'affichage central et la vitesse de charge | Le même message, dans la goutte |
| Fichiers | LocalSend, Connect | On lâche des fichiers sur la barre : la goutte les garde, puis on les envoie ou on les repose |

**Ce qui la rend à nous** : elle tombe de sa place dans la barre, jamais du centre ; elle est en Brume, jamais noire ; elle s'en va quand elle n'a rien à dire. Au repos, il n'y a
rien à l'écran. Elle ne vient pas au-dessus du plein écran, ni pendant Calme sauf un appel permis.

## 5. Ce que cela change dans les règles

| Règle | Aujourd'hui | Avec la goutte |
|---|---|---|
| R-4.3.1 | La fenêtre se replie en bande, puis rejoint son icône | Elle se ramasse en goutte et rejoint son icône. Toujours pas d'effet Genie : la fenêtre ne se tord pas |
| R-7.2, Q-54 | La pousse | Le même départ et les mêmes durées ; un pont de Brume tient la source le temps du départ |
| ADR-0074 P1, P4 | Une ligne ; l'arrondi des menus | La goutte est ronde pendant le mouvement ; posée, elle garde l'arrondi des menus. Elle peut s'ouvrir plus grand |
| ADR-0036 | Un groupe est rangé dans une disposition | Un groupe se fait aussi en rapprochant deux fenêtres |

**Ce qui ne change pas** : ni réfraction, ni effet de loupe, ni reflet sur les bords ; pas de pastille noire au centre ; pas d'agrandissement des icônes ni de rebond au lancement ;
D1b à refaire avec la goutte.

## 6. Fluide d'abord

L'effet ne coûte rien à la personne : il n'attend pas et ne fait pas attendre.

- **L'app est utilisable tout de suite** : le clavier et le pointeur vont à la fenêtre dès le début du mouvement.
- **350 ms au plus à l'ouverture**, et on peut l'interrompre : un geste contraire repart de là où elle en est.
- **Une seule forme calculée à la fois**, par la carte graphique, dans la zone du mouvement et jamais sur tout l'écran. Rien ne tourne au repos (P1).
- **Le flou est déjà prêt** : la goutte réutilise celui du fond et ne le recalcule pas à chaque image.
- **Si deux images de suite sont en retard**, la goutte saute à sa fin. Elle ne traîne jamais.
- **Batterie et économie d'énergie** : le même geste, avec le pont plus simple. Le seuil est le même que sur secteur (Q-164).
- **Réduire les animations** : un fondu de 100 ms au plus. **Réduire la transparence** : une forme pleine.

## 7. Les étapes

Chaque étape se garde ou s'enlève seule. Une étape qui rate son seuil ne sort pas (Q-82).

| N° | Étape | Ce qui la prouve |
|---|---|---|
| G0 | **Un prototype à jeter**, dans l'extension du compositeur : une fenêtre et son icône, sur l'ordinateur du propriétaire | 95 % des images à l'heure, sur secteur et sur batterie en économie d'énergie. Sinon on simplifie, ou on s'arrête là |
| G1 | **Les règles** : un ADR, le cahier (§ 5), les valeurs en tokens | Le propriétaire a signé |
| G2 | **Les fenêtres** : ouvrir, réduire, revenir, fermer | P3 ; Réduire les animations ; la même chose sans l'extension, en fondu |
| G3 | **Tout ce qui s'ouvre d'un endroit** : menus, Réglages rapides, Le Fil, José, dossiers, Regard, bannières | Chaque surface du § 2 a son essai et ses captures ; 95 % des ouvertures en 300 ms (Q-166) |
| G4 | **Les groupes de fenêtres** | Joindre, séparer, réduire, revenir ; huit fenêtres sans image perdue |
| G5 | **La capsule élargie** : musique, minuteries, appels, puis la journée, la charge et le son | Les moments ne se recouvrent pas ; rien pendant Calme ; tout au clavier et au lecteur d'écran |
| G6 | **Les fichiers posés sur la barre** | Rien n'est copié ni envoyé sans un geste ; `PRIVACY` à jour |
| G7 | **Le contrôle final** | P1, P2, P3, C1 et D1b refaits avec la goutte |

G2 vient avant G3 et G4 ; G5 attend G3. G0 suffit pour savoir si tout le reste est possible.
