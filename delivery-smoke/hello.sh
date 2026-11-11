#!/usr/bin/env sh
set -eu
echo "Delivery works."
echo "  run=${DELIVERY_RUN:-?} release=${DELIVERY_RELEASE:-?} stage=${DELIVERY_STAGE:-?}"
echo "  commit=${DELIVERY_COMMIT:-?} pipeline=${DELIVERY_PIPELINE:-?}"
printf '{"ok":"true","run":"%s"}\n' "${DELIVERY_RUN:-?}" > "$DELIVERY_OUTPUTS"
echo "  (trigger check)"
