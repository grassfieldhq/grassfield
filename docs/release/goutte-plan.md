# Le plan de la goutte

**Demandé par le propriétaire le 31 décembre 2026 (Q-190), pour la rc24 (Q-191).** Il veut trois choses dans un seul plan : l'effet de goutte pour les apps du
Dock, à l'ouverture et à la fermeture ; les fenêtres qui se tiennent en groupe ; et une capsule « En cours » qui en montre plus. **La goutte leur est réservée** : le même jour, il
a écarté les menus et tout ce qui s'ouvre ailleurs, où ce serait trop. La rc23 ne porte que des corrections ; ce chantier est seul dans la rc24, une exception à Q-163.
Les règles sont dans le cahier ; le § 5 dit celles qui changent.

Deux vidéos montrent l'habitude que le propriétaire aime, sur d'autres systèmes : des fenêtres qui se rejoignent comme deux gouttes, et une île en haut de l'écran. On en garde
**quoi**, jamais **comment**. La maquette « La goutte de Brume » montre notre forme.

## 1. L'idée

**La Brume se comporte comme de l'eau, là où cela compte.** Une app lancée depuis le Dock se détache de son icône, comme une goutte, et y retourne quand on la ferme ; ce qui est en cours
tombe de la barre et y remonte. Un effet rare se remarque ; partout, il fatigue. Le repli (R-4.3.1) devient la goutte ; la pousse (R-7.2) reste pour tout le reste.

## 2. Où elle se voit

| Endroit | S'ouvre | Se ferme |
|---|---|---|
| Une fenêtre lancée depuis le Dock | se détache de son icône | y retourne, réduite ou fermée |
| La capsule « En cours » | tombe de son élément dans la barre | y remonte |

**Nulle part ailleurs** (décision du propriétaire). Les menus, Réglages rapides, Le Fil, José, la Recherche, Apps, les dossiers du Dock, Regard et les bannières gardent leur mouvement
d'aujourd'hui.

Sans source visible, il n'y a pas de goutte, comme aujourd'hui (Q-54) : une fenêtre ouverte par une autre app apparaît en fondu.

## 3. Les fenêtres en groupe

Le socle existe : les fenêtres rangées ensemble (`docs/specs/tiling.md` TL29), leur bord commun (TL30) et les Plateaux.

- Deux fenêtres qu'on rapproche se rejoignent par un pont de Brume, le temps de se joindre, puis partagent une hauteur et un bord. On les sépare en tirant sur l'une.
- Au-dessus du groupe, un petit onglet : une poignée pour tout déplacer, « Enregistrer… », la disposition (colonnes, fenêtre principale et
  colonne, grille) et la réduction.
- Réduire le groupe envoie chaque fenêtre dans l'icône de son app, l'une après l'autre ; il revient entier.
- On peut garder un groupe dans une mise en place, et il se rejoint quand on l'ouvre.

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
| R-7.2, Q-54 | La pousse | Elle ne change pas, sauf pour une fenêtre lancée depuis le Dock : le même départ et les mêmes durées, avec un pont de Brume qui tient l'icône le temps du départ |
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
- **Si deux images de suite prennent 50 ms ou plus** (moins de 20 par seconde), la goutte saute à sa fin. Elle ne traîne jamais. Une seule image en retard,
  fréquente quand une app démarre, ne se voit pas.
- **Batterie et économie d’énergie** : le même geste, sans le fil. Le seuil est le même que sur secteur (Q-164).
- **Réduire les animations** : un fondu de 100 ms au plus. **Réduire la transparence** : une forme pleine.

## 7. Les étapes

Chaque étape se garde ou s'enlève seule. Une étape qui rate son seuil ne sort pas (Q-82).

| N° | Étape | Ce qui la prouve |
|---|---|---|
| G0 | **Un prototype à jeter**, dans l'extension du compositeur : une fenêtre et son icône, sur l'ordinateur du propriétaire | 95 % des images à l'heure, sur secteur et sur batterie en économie d'énergie. Sinon on simplifie, ou on s'arrête là |
| G1 | **Les règles** : un ADR, le cahier (§ 5), les valeurs en tokens | Le propriétaire a signé |
| G2 | **Les fenêtres** : ouvrir, réduire, revenir, fermer | P3 ; Réduire les animations ; la même chose sans l'extension, en fondu |
| G3 | **Les groupes de fenêtres** | Joindre, séparer, réduire, revenir ; huit fenêtres sans image perdue |
| G4 | **La capsule élargie** : musique, minuteries, appels, puis la journée, la charge et le son | Les moments ne se recouvrent pas ; rien pendant Calme ; tout au clavier et au lecteur d'écran |
| G5 | **Les fichiers posés sur la barre** | Rien n'est copié ni envoyé sans un geste ; `PRIVACY` à jour |
| G6 | **Le contrôle final** | P1, P2, P3, C1 et D1b refaits avec la goutte |

G2 vient avant G3 et G4. G0 suffit pour savoir si tout le reste est possible.
