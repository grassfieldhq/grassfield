# Grassfield — kit de marque proposé

English: [README.en.md](README.en.md).

**Statut : identité en cours de validation.** Depuis le 13 décembre 2026, le symbole est « Horizon », choisi par le propriétaire après trois séries d’esquisses (`branding/concepts/grassfield-horizon-v7/`) ; il remplace « Deux reliefs » du 31 octobre, dont les pistes restent conservées comme provenance. C’est un dessin vectoriel en formes pleines, calculé par `branding/brandkit-proposal/build-horizon.py`. Il est intégré aux ressources du logo système ; les autres éléments restent proposés. La validation visuelle et juridique reste à faire avant lancement public ou dépôt.

Ouvrir [la planche de marque](brandboard.html) dans un navigateur. Les images de concept dont la marque est issue ne font pas partie du dépôt public. Les SVG et leurs exports PNG transparents sont dans [assets](assets/).

## Idée

Deux collines des hauts plateaux des Grassfields de l’Ouest Cameroun, au petit matin : une colline proche et une plus lointaine, plus haute, aux profils en cloche, séparées par un filet de brume et posées au-dessus de la ligne d’horizon. Cette ligne est celle de l’interface : les indicateurs du Dock et le filet de la fenêtre active. Les deux collines portent le principe « Deux reliefs » du cahier des charges, un plan proche et un plan lointain. Ni astre ni nuage : un soleil au-dessus de montagnes est l’icône universelle « image », et deux dômes ronds se lisent comme un nuage ; les pieds évasés des collines l’évitent. Le nom officiel de l’offre actuelle est **Grassfield Desktop** ; **Grassfield OS** désigne l’ISO et son installateur à venir. La signature « Grassfield » fonctionne seule lorsque le contexte est clair. Éviter d’attribuer au symbole une signification culturelle traditionnelle précise qui n’a pas été vérifiée.

## Logo

- `symbol-black`, `symbol-white`, `symbol-green` : symbole seul, respectivement pour fond clair, fond sombre et usages de marque sur fond clair.
- `lockup-horizontal-black/white` : signature principale avec nom, pour site, documents et communications.
- `lockup-stacked-black/white` : signature centrée, pour compositions verticales.
- Chaque variante est fournie en SVG éditable et en PNG transparent exporté à 1 024 px de largeur. Les signatures SVG utilisent du texte Fraunces SemiBold : installer Fraunces ou convertir le texte en tracés avant de transmettre à un imprimeur. Le PNG garde le rendu local.

**Zone de protection proposée :** garder autour du symbole un espace libre au moins égal à 20 % de sa hauteur. Pour une signature, appliquer cette même marge autour de l’ensemble. Ne pas déformer, incliner, encadrer, ajouter d’ombre, de contour ou de dégradé au symbole. Sur photo, placer le logo dans une zone calme offrant un contraste suffisant ; sinon utiliser une surface unie.

**Tailles :** pour la communication, commencer à 32 px de largeur pour le symbole et 200 px de largeur pour la signature horizontale. Ce sont des repères provisoires : sous 32 px, la brume entre les deux collines du symbole complet devient trop fine ; l’interface utilise alors la version optique ci-dessous. Vérifier sur écran et en impression. Ne pas réduire le PNG au lieu de partir du SVG.

**Version optique (16–24 px) :** l’interface utilise deux fichiers sur la grille de 24 unités, chacun un seul tracé plein où la brume est une vraie découpe. `branding/icons/symbolic/grassfield-logo-full.svg` est le symbole complet, pour 32 px et plus : site, kit de marque, écran de démarrage. `branding/icons/symbolic/grassfield-logo.svg` est sa version optique pour 16–24 px (barre de menus, fenêtre « À propos », réglages, recherche) : les mêmes collines, avec une brume élargie (environ 1,3 px à 16 px et 2 px à 24 px ; celle du symbole complet fait 1,1 px à 32 px) et une ligne d’horizon de 2 pixels entiers à 16 px (3 à 24 px). Le symbole complet pose la sienne sur des pixels entiers à 32 et 64 px. Cette version optique suit le statut du symbole : sa validation juridique reste au propriétaire. À l’écran, l’interface dessine la marque avec un composant (`GrassfieldMark`) : les collines viennent de `ui/Grassfield/Ui/mark/grassfield-mark-hills{,-optical}.svg` (la même géométrie, sans la ligne) et la ligne d’horizon est tracée sur des pixels entiers à toutes les tailles et à toutes les échelles d’affichage ; les proportions sont celles de la version optique sous 32 px et du symbole complet à partir de 32 px.

## Couleurs

| Rôle | Couleur | Usage |
|---|---|---|
| Encre | `#0C1A15` | Texte, symbole sur fond clair |
| Blanc | `#FFFFFF` | Fond clair, symbole sur fond sombre |
| Vert Grassfield | `#27723F` | Accent principal, logo sur fond clair ; accent clair existant du produit |
| Vert lumière | `#52AE71` | Accent sur fond sombre ; accent sombre existant du produit |
| Surface claire | `#F4F7F2` | Fond de communication proposé |
| Forêt | `#173C2B` | Fond de communication proposé |

Contrastes calculés : encre/blanc **17,88:1**, vert Grassfield/blanc **5,89:1**, vert lumière/encre **6,52:1**. Ce sont les couleurs de marque des tokens (`color.brand.*`). Vérifier toute autre combinaison et les états réels de l’interface ; ne pas transmettre une information par la couleur seule. Les couleurs proposées pour la communication ne modifient pas les tokens de l’application.

## Typographie

**Inter** : titres en SemiBold, texte en Regular ou Medium. Police de repli : sans-serif système ; le projet utilise Liberation Sans si Inter n’est pas installé. Garder une hiérarchie simple : titre 48/52, intertitre 24/30, corps 16/24 px comme point de départ web. La signature fournie utilise Fraunces SemiBold, le visage des titres du système (ADR-0069), distribuée sous SIL OFL 1.1 avec le module d’interface (`ui/Grassfield/Ui/fonts/Fraunces-VF.ttf`) ; l’affichage SVG dépend de la police installée.

## Ton et applications

Une voix claire, calme et accueillante : phrases courtes, bénéfices concrets, vocabulaire accessible en français comme en anglais. Nommer le produit « Grassfield Desktop » dans les présentations initiales. Pour les supports : surfaces sobres, beaucoup d’espace et une mise en avant mesurée du vert ; les photographies de montagnes peuvent servir de contexte sans gêner la lisibilité. La planche montre des pistes d’application, pas des captures de l’interface réelle.

## Propriété et validation

Le logo Grassfield existant est réservé au propriétaire selon `branding/LICENSES.md`. Ce kit propose une nouvelle identité assistée par IA ; son statut final et ses droits d’utilisation doivent être arrêtés par le propriétaire. Une recherche d’antériorités pour le nom et le symbole, dans les territoires et classes pertinents, ainsi qu’un examen de l’identité globale restent nécessaires avant lancement. Aucun résultat de recherche de disponibilité n’est fourni ici.
