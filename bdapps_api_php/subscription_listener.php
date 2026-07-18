<?php
/**
 * POST /subscription_listener.php
 *
 * Subscription status callback — the bdapps operator posts asynchronous
 * subscription state changes here (REGISTERED, UNREGISTERED, etc.).
 *
 * Reference: SDK class Subscription::getStatus / subscribe / unSubscribe
 *            in sdk_file.php.
 *
 * Production credentials (Quiz App BD · APP_139081) are loaded here.
 * Quiz App BD does NOT use these callback notifications (the Flutter
 * client polls via check_subscription.php). This endpoint is kept for
 * completeness so the operator has somewhere to deliver async events.
 */

header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: POST, GET, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type");
header('Content-Type: application/json; charset=utf-8');

if ($_SERVER['REQUEST_METHOD'] == 'OPTIONS') {
    http_response_code(200);
    exit();
}

ini_set('display_errors', '0');
error_reporting(E_ALL & ~E_DEPRECATED & ~E_USER_DEPRECATED);

require_once __DIR__ . '/sdk_file.php';

// Production credentials (Quiz App BD · APP_139081)
$appId    = 'APP_139081';
$password = '6ca29fdacbd5bad5fdf2e680e070c6a5';

// 1) Accept inbound JSON body from the operator.
$rawBody = file_get_contents('php://input');
$payload = $rawBody !== '' ? json_decode($rawBody, true) : [];
if (!is_array($payload)) {
    $payload = [];
}

// 2) Identify the subscriber.
$subscriberId = '';
if (!empty($payload['subscriberId'])) {
    $subscriberId = (string)$payload['subscriberId'];
} elseif (!empty($payload['address'])) {
    $subscriberId = (string)$payload['address'];
}

$statusRaw = '';
if (!empty($payload['subscriptionStatus'])) {
    $statusRaw = (string)$payload['subscriptionStatus'];
} elseif (!empty($payload['status'])) {
    $statusRaw = (string)$payload['status'];
}

$status = strtoupper(trim($statusRaw));

// 3) Persist the callback so the quiz engine can reconcile state.
$logLine = sprintf(
    "[%s] callback subscriber=%s status=%s raw=%s\n",
    date('Y-m-d H:i:s'),
    $subscriberId,
    $status,
    $rawBody
);
@file_put_contents('subscription_callback.log', $logLine, FILE_APPEND);

// 4) Optional: double-check via Subscription::getStatus for parity.
if ($subscriberId !== '' && strpos($subscriberId, 'tel:') === 0) {
    try {
        $subscription = new Subscription(
            'https://developer.bdapps.com/subscription/getStatus',
            $password,
            $appId
        );
        $verified = $subscription->getStatus($subscriberId);
        @file_put_contents(
            'subscription_callback_verified.log',
            '[' . date('Y-m-d H:i:s') . '] ' . $subscriberId
                . ' callback=' . $status
                . ' verified=' . json_encode($verified) . PHP_EOL,
            FILE_APPEND
        );
    } catch (Throwable $e) {
        @file_put_contents(
            'subscription_callback_errors.log',
            '[' . date('Y-m-d H:i:s') . '] Subscription::getStatus failed: '
                . $e->getMessage() . PHP_EOL,
            FILE_APPEND
        );
    }
}

// 5) Acknowledge to the operator.
echo json_encode([
    'statusCode'   => 'S1000',
    'statusDetail' => 'Subscription callback received',
    'subscriberId' => $subscriberId,
    'status'       => $status,
]);