<?php
/**
 * POST /verify_otp.php
 *
 * Proxies the official BDApps `POST /otp/verify` contract. A successful
 * response carries `subscriptionStatus: REGISTERED` and a masked
 * `subscriberId` — the Flutter client treats REGISTERED as the trigger
 * for dashboard access.
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function jsonResponse(array $payload, int $status = 200): void
{
    http_response_code($status);
    echo json_encode($payload, JSON_UNESCAPED_SLASHES);
    exit;
}

$rawBody = file_get_contents('php://input');
$jsonBody = $rawBody !== '' ? json_decode($rawBody, true) : [];
$jsonBody = is_array($jsonBody) ? $jsonBody : [];
$input = array_merge($_POST, $jsonBody);

$referenceNo = trim((string)($input['referenceNo'] ?? ''));
$otp = trim((string)($input['otp'] ?? ''));

if ($referenceNo === '' || $otp === '') {
    jsonResponse([
        'statusCode' => 'E1856',
        'statusDetail' => 'referenceNo and otp are required',
        'subscriptionStatus' => 'UNREGISTERED',
        'subscriberId' => null,
        'version' => '1.0',
    ], 422);
}

// OTP must be 4-8 digits per BDApps Swagger.
if (!preg_match('/^[0-9]{4,8}$/', $otp)) {
    jsonResponse([
        'statusCode' => 'E1850',
        'statusDetail' => 'OTP must be 4-8 digits',
        'subscriptionStatus' => 'UNREGISTERED',
        'subscriberId' => null,
        'version' => '1.0',
    ], 422);
}

$appId = 'APP_139081';
$password = '6ca29fdacbd5bad5fdf2e680e070c6a5';

$requestData = [
    'applicationId' => $appId,
    'password' => $password,
    'referenceNo' => $referenceNo,
    'otp' => $otp,
    'version' => '1.0',
];
$requestJson = json_encode($requestData);

$ch = curl_init('https://developer.bdapps.com/subscription/otp/verify');
if ($ch === false) {
    jsonResponse([
        'statusCode' => 'HTTP_500',
        'statusDetail' => 'Unable to initialize BDApps connection',
        'subscriptionStatus' => 'UNKNOWN',
        'subscriberId' => null,
        'version' => '1.0',
    ], 502);
}

curl_setopt_array($ch, [
    CURLOPT_POST => true,
    CURLOPT_POSTFIELDS => $requestJson,
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_CONNECTTIMEOUT => 10,
    CURLOPT_TIMEOUT => 30,
    CURLOPT_SSL_VERIFYPEER => true,
    CURLOPT_SSL_VERIFYHOST => 2,
    CURLOPT_HTTPHEADER => [
        'Content-Type: application/json;charset=utf-8',
        'Accept: application/json;charset=utf-8',
        'Content-Length: ' . strlen($requestJson),
    ],
]);

$responseJson = curl_exec($ch);
$curlError = curl_error($ch);
$httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
curl_close($ch);

if ($responseJson === false) {
    jsonResponse([
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps connection failed: ' . $curlError,
        'subscriptionStatus' => 'UNKNOWN',
        'subscriberId' => null,
        'version' => '1.0',
    ], 502);
}

$response = json_decode($responseJson, true);
if (!is_array($response)) {
    jsonResponse([
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps returned an invalid response',
        'subscriptionStatus' => 'UNKNOWN',
        'subscriberId' => null,
        'version' => '1.0',
    ], 502);
}

$statusCode = (string)($response['statusCode'] ?? '');
$statusDetail = (string)($response['statusDetail'] ?? '');
$subscriptionStatus = strtoupper((string)($response['subscriptionStatus'] ?? 'UNREGISTERED'));
$version = (string)($response['version'] ?? '1.0');
$maskedSubscriber = $response['subscriberId'] ?? null;

if ($maskedSubscriber !== null) {
    $maskedSubscriber = (string)$maskedSubscriber;
}

jsonResponse([
    'statusCode' => $statusCode,
    'statusDetail' => $statusDetail,
    'subscriptionStatus' => $subscriptionStatus,
    'isSubscribed' => $subscriptionStatus === 'REGISTERED',
    'subscriberId' => $maskedSubscriber,
    'version' => $version,
]);