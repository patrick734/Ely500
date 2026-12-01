#!/usr/bin/env bash
# Verifies Ely500Index and Ely500Zap on the Elysium explorer (Blockscout). Uses the same basket settings as the
# deploy script (override with the same TOKENS, UNITS, ROUTE_FEES, ROUTE_SPACINGS, MINT_FEE_BPS, REDEEM_FEE_BPS,
# FEE_RECIPIENT, NAME and SYMBOL if you changed them).
#
#   OWNER=0x… ./script/verify.sh <index address> <zap address>
set -euo pipefail
cd "$(dirname "$0")/.."
INDEX=${1:?Usage: OWNER=0x… ./script/verify.sh <index address> <zap address>}
ZAP=${2:?Usage: OWNER=0x… ./script/verify.sh <index address> <zap address>}
OWNER=${OWNER:?Set OWNER to the address that deployed (the owner)}
PM=${POOL_MANAGER:-0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1}
TOKENS=${TOKENS:-0x437c847644ff22Cbcf0eA56896aA25504Aad93b4,0x11265018bF2d5a99fb71EFaE73aD670203C1dF44}
UNITS=${UNITS:-100000000000000000,500000000000000000}
ROUTE_FEES=${ROUTE_FEES:-3000,3000}
ROUTE_SPACINGS=${ROUTE_SPACINGS:-60,60}
IFS=, read -ra F <<< "$ROUTE_FEES"
IFS=, read -ra S <<< "$ROUTE_SPACINGS"
ROUTES=""
for i in "${!F[@]}"; do ROUTES+="${ROUTES:+,}(${F[$i]},${S[$i]},0x0000000000000000000000000000000000000000)"; done

IARGS=$(cast abi-encode "constructor(string,string,address[],uint256[],uint16,uint16,address,address)" \
  "${NAME:-Ely500 Index}" "${SYMBOL:-iE500}" "[$TOKENS]" "[$UNITS]" "${MINT_FEE_BPS:-10}" "${REDEEM_FEE_BPS:-10}" "$OWNER" "${FEE_RECIPIENT:-$OWNER}")
ZARGS=$(cast abi-encode "constructor(address,address,address,address[],(uint24,int24,address)[])" "$PM" "$INDEX" "$OWNER" "[$TOKENS]" "[$ROUTES]")

for c in "$INDEX src/Ely500Index.sol:Ely500Index $IARGS" "$ZAP src/Ely500Zap.sol:Ely500Zap $ZARGS"; do
  set -- $c
  forge verify-contract "$1" "$2" --chain 99901 --verifier blockscout --verifier-url https://elysium.kinetiq.xyz/api/ --constructor-args "$3" --watch
  echo "Explorer: https://elysium.kinetiq.xyz/explorer/address/$1"
done
