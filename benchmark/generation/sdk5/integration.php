<?php

declare(strict_types=1);

use GuzzleHttp\Psr7\Response;
use GuzzleHttp\Psr7\Utils;
use Psr\Http\Message\{RequestInterface,ResponseInterface};
use SDKClient\Authentication\{Bearer, Security};
use SDKClient\Authentication\OAuth2\ScopeAwareTokenProvider;
use SDKClient\Transport\Transport;
use SDKRuntime\Connector;

$loader = require __DIR__.'/rt4/vendor/autoload.php';
foreach (['casafari-sdk','commercetools-sdk','stripe-sdk'] as $name) {
    $package = __DIR__."/$name";
    $meta = json_decode(file_get_contents("$package/composer.json"), true, flags:JSON_THROW_ON_ERROR);
    $loader->addPsr4(array_key_first($meta['autoload']['psr-4']), "$package/src");
}

function check(bool $ok, string $test): void
{
    if (!$ok) {
        throw new RuntimeException($test);
    }
}

final class Fixture implements Transport
{
    public array $requests = [];
    public function send(RequestInterface $request, bool $stream = false): ResponseInterface
    {
        $this->requests[] = $request;
        return new Response(200, ['Content-Type' => 'application/json'], match($request->getUri()->getPath()) {
            '/login' => '{"access_token":"sample","refresh_token":"refresh"}',
            '/api/v1/references/locations/by-coordinates' => '{"administrative_level":"city","location_id":7,"locations_structure":[{"administrative_level":"country","level":1,"location_id":3,"name":"Spain","zip_codes":["08001"]}],"name":"Barcelona","parent_id":3}',
            default => '{}',
        });
    }
}
final class Tokens implements ScopeAwareTokenProvider
{
    public function __construct(private array $scopes)
    {
    }
    public function grantedScopes(): ?array
    {
        return $this->scopes;
    }
    public function accessToken(): string
    {
        return 'sample';
    }
    public function invalidate(?string $rejected = null): bool
    {
        return true;
    }
}

function setup(string $scheme, Fixture $fixture, ?array $granted = null): Connector
{
    $auth = new Bearer($granted === null ? 'sample' : new Tokens($granted));
    return new Connector('https://api.example.test', http_errors:true, transport:$fixture, security:new Security([$scheme => $auth]));
}

$http = new Fixture();
$connector = setup('HTTPBearer', $http);
$body = new CasafariSDK\DTO\UserManagementLoginRequestSchema();
$body->email = 'ada@example.com';
$body->password = 'sample';
$tokens = CasafariSDK\Api\LoginApi::post($body, connector:$connector);
$query = new CasafariSDK\Query\ApiGetV1ReferencesLocationsByCoordinatesQuery(['latitude' => 41.3874,'longitude' => 2.1686]);
$location = CasafariSDK\Api\ApiV1ReferencesLocationsByCoordinatesApi::get(query:$query, connector:$connector);
check(count($http->requests) === 2, 'Calls');
[$login,$get] = $http->requests;
check($login->getMethod() === 'POST' && !$login->hasHeader('Authorization') &&
      json_decode((string)$login->getBody(), true) === ['email' => 'ada@example.com','password' => 'sample'], 'login');
check($get->getMethod() === 'GET' && $get->getHeaderLine('Authorization') === 'Bearer sample' &&
      $get->getUri()->getQuery() === 'latitude=41.3874&longitude=2.1686', 'coordinates');
check($tokens->access_token === 'sample' && $tokens->refresh_token === 'refresh' && $location->name === 'Barcelona'
    && $location->locations_structure[0]->name === 'Spain' && $location->locations_structure[0]->zip_codes[0] === '08001', 'payload');
echo "Casafari OK: public JSON login, bearer, coordinates, nested typed list and postal code.\n";

$ct = new Fixture();
$connector = setup('oauth_2_0', $ct, ['manage_products:proj','view_products:proj','view_published_products:proj','manage_my_profile:proj','customer_id:customer-1']);

use CommercetoolsSDK\Api\{InStoreKeyStoreKeyProductsKeyProductKeyProductTailoringImagesApi as KeyImages,
    InStoreKeyStoreKeyProductsProductTailoringImagesApi as IdImages, ProductsImagesApi, VariantsImagesApi,
    ProductProjectionsSearchApi, MeApi};

function pathFor(Closure $method, array $fields): object
{
    $type = (new ReflectionFunction($method))->getParameters()[0]->getType()->getName();
    return new $type($fields);
}

$bytes = "\xff\xD8\0\x01+ %&=\n";
$project = ['projectKey' => 'proj'];
$store = $project + ['storeKey' => 'de'];
$uploads = [
    [KeyImages::postByProjectKey(...),$store + ['productKey' => 'a/b'],'/proj/in-store/key=de/products/key=a%2Fb/product-tailoring/images'],
    [IdImages::postByProjectKeyAndProductID(...),$store + ['productID' => 'p'],'/proj/in-store/key=de/products/p/product-tailoring/images'],
    [ProductsImagesApi::postByProjectKeyAndID(...),$project + ['ID' => 'p'],'/proj/products/p/images'],
    [VariantsImagesApi::postByProjectKeyAndID(...),$project + ['ID' => 'v'],'/proj/variants/v/images'],
];
foreach ($uploads as [$fn,$params,$expected]) {
    $path = pathFor($fn, $params);
    $enum = (new ReflectionFunction($fn))->getParameters()[3]->getType()->getName();
    foreach (['image/jpeg','image/png','image/gif'] as $mime) {
        $body = $mime === 'image/png' ? Utils::streamFor($bytes) : $bytes;
        $fn($path, $body, contentType:$mime === 'image/jpeg' ? null : $enum::from($mime), connector:$connector);
        $req = end($ct->requests);
        check(
            $req->getMethod() === 'POST' && $req->getUri()->getPath() === $expected,
            "Expected $expected, got ".$req->getUri()->getPath()
        );
        check($req->getHeaderLine('Authorization') === 'Bearer sample' && $req->getHeaderLine('Content-Type') === $mime
            && (string)$req->getBody() === $bytes, 'binary payload');
    }
}
$form = 'limit=10&text.en=caf%C3%A9+%26+tea&filter=one&filter=two';
ProductProjectionsSearchApi::postByProjectKey('proj', $form, connector:$connector);
$request = end($ct->requests);
check($request->getMethod() === 'POST' && $request->getUri()->getPath() === '/proj/product-projections/search' &&
      str_starts_with($request->getHeaderLine('Content-Type'), 'application/x-www-form-urlencoded') &&
      (string)$request->getBody() === $form && count($ct->requests) === 13, 'form');
echo "commercetools OK: four uploads with JPEG, PNG and GIF. Pre-encoded form preserved.\n";

MeApi::getByProjectKey('proj', 'customer-1', connector:$connector);
check(count($ct->requests) === 14 && end($ct->requests)->getUri()->getPath() === '/proj/me', 'profile scope');
try {
    MeApi::getByProjectKey('proj', 'customer-9', connector:$connector);
    throw new RuntimeException('Scope mismatch accepted');
} catch (InvalidArgumentException $expected) {
    check(str_contains($expected->getMessage(), 'schemes and scopes') && count($ct->requests) === 14, 'rejection');
}
echo "commercetools OK: scoped identity accepted and incorrect identity blocked before sending.\n";

$stripe = new Fixture();
$connector = setup('bearerAuth', $stripe);
$queryType = (new ReflectionMethod(StripeSDK\Api\V1AccountApi::class, 'get'))->getParameters()[1]->getType()->getName();
$inputs = new $queryType();
$expand = (new ReflectionProperty($inputs, 'expand'))->getType()->getName();
$inputs->expand = new $expand(['settings','business_profile']);
StripeSDK\Api\V1AccountApi::get(query:$inputs, connector:$connector);
$query = $stripe->requests[0]->getUri()->getQuery();
check($query === 'expand%5B0%5D=settings&expand%5B1%5D=business_profile', "Indexed Stripe query: $query");
echo "Stripe OK: indexed expand[] values.\n";

$payload = new StripeSDK\DTO\PostSubscriptionsBody();
$item = new StripeSDK\DTO\PostSubscriptionsBodyItemsItem();
$typed = array_filter((new ReflectionProperty($item, 'tax_rates'))->getType()->getTypes(), fn ($t) => !$t->isBuiltin());
$taxRates = $typed ? current($typed)->getName() : null;
$list = ['txr_A','txr_B'];
$item->tax_rates = $taxRates ? new $taxRates($list) : $list;
$items = (new ReflectionProperty($payload, 'items'))->getType()->getName();
$payload->items = new $items([$item]);
StripeSDK\Api\V1SubscriptionsApi::post(body:$payload,connector:$connector);
$post = (string)$stripe->requests[1]->getBody();
check($post === 'items%5B0%5D%5Btax_rates%5D%5B0%5D=txr_A&items%5B0%5D%5Btax_rates%5D%5B1%5D=txr_B',"Nested Stripe form: $post");
echo "Stripe OK: nested tax rates on a subscription.\n";
