#!/usr/bin/env bash
set -euo pipefail
export COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_HOME=/tmp/home COMPOSER_CACHE_DIR=/m/cache
cd /m
mkdir -p contracts out
fetch() {
  local name=$1 repo=$2 rev=$3
  local archive=/m/$name.tar.gz
  if ! test -s "$archive"; then
   curl -fsSL --retry 2 -o "$archive" "https://codeload.github.com/$repo/tar.gz/$rev"
  fi
  echo "$4  $archive" | sha256sum --check
  local root
  root=$(tar -tzf "$archive"|sed -n 1p)
  [[ $root == *"-$rev/" ]]
  if ! test -f "contracts/$name/ok"; then
    mkdir -p "/tmp/$name"
    tar -xf "$archive" --strip-components=1 -C "/tmp/$name"
    case $name in
     commercetools-sdk)
      local patch=/repos/$name/contract/categories-oauth-alternatives.patch
      sed 's/\r$//' "$patch" > /tmp/ct.patch
      git -C "/tmp/$name" apply --check /tmp/ct.patch
      git -C "/tmp/$name" apply /tmp/ct.patch
      mkdir -p "contracts/$name"
      tar -cf "contracts/$name/api.tar" -C "/tmp/$name/api-specs" api
      ;;
     mollie-sdk)
      mkdir -p "contracts/$name"
      php /repos/$name/contract/prepare.php "/tmp/$name/Postman Collections/Mollie_v2_API_-_APIKey_authentication.json" "contracts/$name/mollie.json"
      ;;
     rick-and-morty-sdk)
      mkdir -p "contracts/$name"
      cp /tmp/$name/*.postman_collection.json "contracts/$name/rick.postman_collection.json"
      ;;
    esac
    echo "$rev" > "contracts/$name/ok"
  fi
}
fetch rick-and-morty-sdk loopDelicious/rick-and-morty-postman 452f93ae87e1e8cf403f4f2329c7649cd7c78d71 cd99fc40bfe74c193d59509cc281f19fe45b98e91ceead07d4ebe5b37616b376
fetch mollie-sdk mollie/postman-collection d399ad28bfb83583c1d7edff8a700335da8348d4 bd1ecb077b3a67b7db68ea817a11a81e4106217402eab08792aa21084061f050
fetch commercetools-sdk commercetools/commercetools-api-reference d77630ebeffc5fce15e4629c72deb3fbe6f80803 c6c9809601acbd02648e1c4c29c8266d260c7ef6c5f2bbf3fa67b60a674bfada
mkdir -p /tmp/v4 /tmp/rt3 /tmp/rt4
tar -xf /baseline.tar -C /tmp/v4
cd /tmp/v4
composer install --no-dev --no-progress --no-plugins --no-scripts --prefer-dist >/m/out/v4-install.log 2>&1 || { tail -18 /m/out/v4-install.log; exit 1; }
for n in 3 4; do
 cd /tmp/rt$n
 if [ "$n" = 3 ]; then req="sdk-generator/sdk-runtime:3.0.0 sdk-generator/typed-array:1.5.0";else req="sdk-generator/sdk-runtime:4.0.0 sdk-generator/typed-array:2.0.0 sdk-generator/sdk-client:0.2.0";fi
 composer require $req --no-progress --no-plugins --no-scripts --prefer-dist >/m/out/rt$n-install.log 2>&1 || { tail -18 /m/out/rt$n-install.log; exit 1; }
done
for name in v4 rt3 rt4;do
 cd /tmp/$name
 cp composer.lock /m/out/$name.lock
 tar -cf /m/$name-package.tar .
 du -sb vendor
done
mkdir -p /tmp/v5
cd /tmp/v5
cp /repos/sdk-generator/composer.json .
composer install --no-dev --no-progress --no-plugins --no-scripts --prefer-dist >/m/out/v5-install.log 2>&1 || { tail -18 /m/out/v5-install.log; exit 1; }
cp composer.lock /m/out/v5.lock
tar -cf /m/v5-package.tar .
du -sb vendor
