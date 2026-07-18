<?php
/**
 * POST /subscribe.php
 *
 * Proxies `POST /subscription/send` with `action=1` per the official
 * BDApps Swagger. This is the authoritative activation call — the
 * Flutter client invokes it right after OTP verification.
 *
 * Reference: SDK class `Subscription::subscribe` in `sdk_file.php`,
 * but kept standalone so the endpoint does not depend on the SDK file
 * being reachable on the production host.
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

// Per Swagger, `subscriberId` is required. If the masked tel: form was
// provided by the client (e.g. from a previous OTP verify response),
// forward it verbatim. Numeric-only inputs are normalised to the
// canonical `tel:8801XXXXXXXXX` form.
if ($rawSubscriber !== '' && stripos($rawSubscriber, 'tel:') === 0) {
    $subscriberId = $rawSubscriber;
} elseif ($rawSubscriber !== '') {
    $digits = preg_replace('/\D+/', '', $rawSubscriber);
    if (strpos($digits, '880') === 0 && strlen($digits) === 13) {
        $digits = '0' . substr($digits, 3);
    } elseif (strpos($digits, '88') === 0 && strlen($digits) === 12) {
        $digits = '0' . substr($digits, 2);
    }
    if (!preg_match('/^01[3-9][0-9]{8}$/', $digits)) {
        jsonResponse([
            'success' => false,
            'subscriptionStatus' => 'UNREGISTERED',
            'statusCode' => 'E1317',
            'statusDetail' => 'Invalid mobile number format',
            'version' => '1.0',
            'subscriberId' => $rawSubscriber,
            'action' => '1',
        ], 422);
    }
    $subscriberId = 'tel:88' . $digits;
} elseif ($rawMobile !== '') {
    $digits = preg_replace('/\D+/', '', $rawMobile);
    if (strpos($digits, '880') === 0 && strlen($digits) === 13) {
        $digits = '0' . substr($digits, 3);
    } elseif (strpos($digits, '88') === 0 && strlen($digits) === 12) {
        $digits = '0' . substr($digits, 2);
    }
    if (!preg_match('/^01[3-9][0-9]{8}$/', $digits)) {
        jsonResponse([
            'success' => false,
            'subscriptionStatus' => 'UNREGISTERED',
            'statusCode' => 'E1317',
            'statusDetail' => 'Invalid mobile number format',
            'version' => '1.0',
            'subscriberId' => null,
            'action' => '1',
        ], 422);
    }
    $subscriberId = 'tel:88' . $digits;
} else {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNREGISTERED',
        'statusCode' => 'E1312',
        'statusDetail' => 'subscriberId or user_mobile is required',
        'version' => '1.0',
        'subscriberId' => null,
        'action' => '1',
    ], 422);
}

$appId = 'APP_139081';
$password = '6ca29fdacbd5bad5fdf2e680e070c6a5';

$requestData = [
    'applicationId' => $appId,
    'password' => $password,
    'subscriberId' => $subscriberId,
    'version' => '1.0',
    'action' => '1',
];
$requestJson = json_encode($requestData);

@file_put_contents(
    'subscribe_request.log',
    '[' . date('Y-m-d H:i:s') . '] action=1 ' . $subscriberId . PHP_EOL,
    FILE_APPEND
);

$ch = curl_init('https://developer.bdapps.com/subscription/send');
if ($ch === false) {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNREGISTERED',
        'statusCode' => 'HTTP_500',
        'statusDetail' => 'Unable to initialize BDApps connection',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
        'action' => '1',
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

@file_put_contents(
    'subscribe_response.log',
    '[' . date('Y-m-d H:i:s') . '] action=1 HTTP=' . $httpCode
        . ' body=' . (string)$responseJson . PHP_EOL,
    FILE_APPEND
);

if ($responseJson === false) {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNREGISTERED',
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps connection failed: ' . $curlError,
        'version' => '1.0',
        'subscriberId' => $subscriberId,
        'action' => '1',
    ], 502);
}

$response = json_decode($responseJson, true);
if (!is_array($response)) {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNREGISTERED',
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps returned an invalid response',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
        'action' => '1',
    ], 502);
}

$statusCode = strtoupper((string)($response['statusCode'] ?? ''));
$subscriptionStatus = strtoupper((string)($response['subscriptionStatus'] ?? 'UNREGISTERED'));

// Activation succeeded when the operator confirmed REGISTERED. We also
// accept E1951 with the textual "Registered" / "Already" disambiguator
// — this is the operator's "you were already subscribed" reply for
// whitelisted test MSISDNs that were activated by verifyOtp.
$detailLower = strtolower((string)($response['statusDetail'] ?? ''));
$success = $subscriptionStatus === 'REGISTERED'
    || $statusCode === 'S1000'
    || ($statusCode === 'E1951' && (
        str_contains($detailLower, 'registered')
        || str_contains($detailLower, 'already')
    ));

$effectiveStatus = $success ? 'REGISTERED' : 'UNREGISTERED';

jsonResponse([
    'success' => $success,
    'subscriptionStatus' => $effectiveStatus,
    'isSubscribed' => $success,
    'statusCode' => $response['statusCode'] ?? null,
    'statusDetail' => $response['statusDetail'] ?? null,
    'version' => $response['version'] ?? '1.0',
    'subscriberId' => $subscriberId,
    'action' => '1',
]);
