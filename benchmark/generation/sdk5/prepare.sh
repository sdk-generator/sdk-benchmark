#!/usr/bin/env bash
set -euo pipefail
runner=$(cd "$(dirname "$0")" && pwd)
mkdir -p /tmp/specs /tmp/v4 /tmp/v5 /tmp/rt3 /tmp/rt4 /tmp/output
tar -xf /m/local.tar -C /tmp/specs
tar -xf /tmp/specs/commercetools-sdk/api.tar -C /tmp/specs/commercetools-sdk/
for pkg in v4 v5 rt3 rt4;do
  tar -xf /m/$pkg-package.tar -C /tmp/$pkg
done
cp -R /repos/sdk-generator/{bin,src} /tmp/v5/
cp "$runner"/{measure.py,check.php} /tmp/
cd /tmp

measure_calls() (
  python3 measure.py "$1" --version both --repeat 6 --only frankfurter-sdk casafari-sdk elife-sdk --save frankfurter-sdk casafari-sdk
  out="/m/out/$1"
  mkdir /tmp/calls
  cd /tmp/calls
  for v in v4 v5;do
    mkdir "$v"
    tar -xf "$out/frankfurter-sdk-$v.tar" -C "$v"
  done
  ln -s /tmp/rt3 rt3
  ln -s /tmp/rt4 rt4
  cp "$runner"/call.{php,py} .
  python3 call.py "$out" v4 v5 || { tail -12 worker.log; exit 1; }
)

verify_packages() (
  python3 measure.py "$1" --repeat 2 --save stripe-sdk commercetools-sdk casafari-sdk frankfurter-sdk
  out="/m/out/$1"
  for sdk in casafari-sdk commercetools-sdk stripe-sdk;do
    mkdir "$sdk"
    tar -xf "$out/$sdk-v5.tar" -C "$sdk"
  done
  cp "$runner/integration.php" .
  php integration.php | tee "$out/integrations.log"
)

case "${1:-}" in
  pairedRun) measure_calls "$2";;
  matrix) verify_packages "$2";;
  all) verify_packages "$2"; measure_calls "$3";;
  *) python3 measure.py "$@";;
esac
