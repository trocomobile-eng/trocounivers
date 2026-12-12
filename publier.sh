#!/bin/sh
# Publication de Troco avec garde-fous, pour travailler à deux sans se concerter et sans rien effacer.
#
#   ./publier.sh apercu [nom]   aperçu de la branche courante à son adresse propre (nom par défaut : refonte),
#                               sans toucher au site en ligne (attention : l'aperçu utilise les vraies données)
#   ./publier.sh en-ligne       mise en ligne sur troco.app, seulement si tout est sûr :
#                                 - on est sur main, à jour avec GitHub, sans modification non enregistrée ;
#                                 - la version en ligne (son tampon version.json) est contenue dans ce qu'on publie :
#                                   sinon on effacerait du site le travail de l'autre.
#
# Le tampon version.json est ajouté à chaque construction par frontend/vite.config.js.
set -e
cd "$(dirname "$0")"
PROJET=troco-6c56c
SITE=https://troco.app
arret() { echo "ARRÊT : $1" >&2; exit 1; }

construire() {
  (cd frontend && npm ci --no-fund --no-audit && npm run build)
}

case "$1" in
  apercu)
    NOM=${2:-refonte}
    construire
    firebase hosting:channel:deploy "$NOM" --project "$PROJET" --expires 30d
    ;;
  en-ligne)
    git fetch -q origin
    [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || arret "on ne publie en ligne que depuis main (git switch main)."
    [ -z "$(git status --porcelain --untracked-files=no -- . ':(exclude).firebase')" ] ||
      arret "des modifications ne sont pas enregistrées : les enregistrer (git commit) et les pousser d'abord."
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
      arret "main n'est pas identique à GitHub : faire git pull (et git push si on a des enregistrements)."
    TAMPON=$(curl -fsS -H 'Cache-Control: no-cache' "$SITE/version.json" 2>/dev/null || true)
    EN_LIGNE=$(printf '%s' "$TAMPON" | sed -n 's/.*"commit": *"\([0-9a-f]\{40\}\)".*/\1/p')
    if [ -z "$EN_LIGNE" ]; then
      # Première publication avec ce script : la version en ligne n'a pas encore de tampon
      [ "$2" = "--sans-tampon" ] ||
        arret "la version en ligne n'a pas de tampon : impossible de vérifier qu'on n'efface rien. Si l'on est sûr
        qu'elle est dans main (comparer avec l'historique des versions dans la console Firebase), relancer avec
        ./publier.sh en-ligne --sans-tampon"
    else
      git cat-file -e "$EN_LIGNE^{commit}" 2>/dev/null ||
        arret "la version en ligne vient d'un enregistrement ($EN_LIGNE) absent du dépôt : il n'a pas été poussé."
      git merge-base --is-ancestor "$EN_LIGNE" HEAD ||
        arret "la version en ligne ($EN_LIGNE) contient du travail absent de main : le récupérer d'abord."
      printf '%s' "$TAMPON" | grep -q '"modifie": *true' &&
        arret "la version en ligne a été construite avec des modifications non enregistrées : les publier
        effacerait ce travail. Demander à celui qui a publié de les enregistrer et de les pousser."
    fi
    construire
    firebase deploy --only hosting --project "$PROJET"
    echo "En ligne : $SITE ($(git rev-parse --short HEAD))"
    ;;
  *)
    echo "Usage : ./publier.sh apercu [nom] | en-ligne" >&2
    exit 2
    ;;
esac
