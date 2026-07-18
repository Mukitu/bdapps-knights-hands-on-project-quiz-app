<?php
/**
 * POST /check_subscription.php
 *
 * Proxies the official BDApps `POST /subscription/getStatus` contract.
 * The Flutter premium gate treats `subscriptionStatus=REGISTERED` as the
 * only authoritative permission to enter the dashboard.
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

$rawSubscriber = trim((string)($input['subscriberId'] ?? ''));
$rawMobile = trim((string)($input['user_mobile'] ?? ''));

// A masked tel: subscriberId must be forwarded verbatim. Never strip or
// reformat it: the OTP verify response may return an alphanumeric token.
if ($rawSubscriber !== '') {
    $subscriberId = $rawSubscriber;
} else {
    $digits = preg_replace('/\D+/', '', $rawMobile);
    if (strpos($digits, '880') === 0 && strlen($digits) === 13) {
        $digits = '0' . substr($digits, 3);
    } elseif (strpos($digits, '88') === 0 && strlen($digits) === 12) {
        $digits = '0' . substr($digits, 2);
    }

    if (!preg_match('/^01[3-9][0-9]{8}$/', $digits)) {
        jsonResponse([
            'subscriptionStatus' => 'UNREGISTERED',
            'isSubscribed' => false,
            'statusCode' => 'E1317',
            'statusDetail' => 'Invalid mobile number format',
            'version' => '1.0',
            'subscriberId' => null,
        ], 422);
    }
    $subscriberId = 'tel:88' . $digits;
}

$appId = 'APP_139081';
$password = '6ca29fdacbd5bad5fdf2e680e070c6a5';
$requestData = [
    'applicationId' => $appId,
    'password' => $password,
    'subscriberId' => $subscriberId,
    'version' => '1.0',
];
$requestJson = json_encode($requestData);

$ch = curl_init('https://developer.bdapps.com/subscription/getStatus');
if ($ch === false) {
    jsonResponse([
        'subscriptionStatus' => 'UNKNOWN',
        'isSubscribed' => false,
        'statusCode' => 'HTTP_500',
        'statusDetail' => 'Unable to initialize BDApps connection',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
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
        'subscriptionStatus' => 'UNKNOWN',
        'isSubscribed' => false,
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps connection failed: ' . $curlError,
        'version' => '1.0',
        'subscriberId' => $subscriberId,
    ], 502);
}

$response = json_decode($responseJson, true);
if (!is_array($response)) {
    jsonResponse([
        'subscriptionStatus' => 'UNKNOWN',
        'isSubscribed' => false,
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps returned an invalid response',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
    ], 502);
}

$status = strtoupper(trim((string)($response['subscriptionStatus'] ?? 'UNKNOWN')));
$isSubscribed = $status === 'REGISTERED';

// Always return the exact status contract expected by the Flutter gate.
jsonResponse([
    'subscriptionStatus' => $status,
    'isSubscribed' => $isSubscribed,
    'statusCode' => $response['statusCode'] ?? null,
    'statusDetail' => $response['statusDetail'] ?? null,
    'version' => $response['version'] ?? '1.0',
    'subscriberId' => $subscriberId,
]);
