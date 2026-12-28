<?php
/**
 * Plugin Name: Avaye Kavir Phone OTP
 * Description: Phone OTP authentication API for the Avaye Kavir Android app using Faraz SMS pattern.
 * Version: 1.0.0
 * Author: Avaye Kavir
 */
if (!defined('ABSPATH')) exit;

final class AVK_Phone_OTP {
    const NS = 'avaye-kavir/v1';
    const OTP_TTL = 300;
    const RESEND_WAIT = 120;
    const MAX_ATTEMPTS = 5;

    public function __construct() {
        add_action('rest_api_init', array($this, 'routes'));
    }

    public function routes() {
        register_rest_route(self::NS, '/auth/request-otp', array(
            'methods' => 'POST', 'callback' => array($this, 'request_otp'), 'permission_callback' => '__return_true',
        ));
        register_rest_route(self::NS, '/auth/verify-otp', array(
            'methods' => 'POST', 'callback' => array($this, 'verify_otp'), 'permission_callback' => '__return_true',
        ));
        register_rest_route(self::NS, '/auth/me', array(
            'methods' => 'GET', 'callback' => array($this, 'me'), 'permission_callback' => '__return_true',
        ));
        register_rest_route(self::NS, '/auth/logout', array(
            'methods' => 'POST', 'callback' => array($this, 'logout'), 'permission_callback' => '__return_true',
        ));
    }

    private function phone($value) {
        $phone = preg_replace('/\\D+/', '', (string) $value);
        if (strpos($phone, '0098') === 0) $phone = '0' . substr($phone, 4);
        elseif (strpos($phone, '98') === 0 && strlen($phone) === 12) $phone = '0' . substr($phone, 2);
        return preg_match('/^09[0-9]{9}$/', $phone) ? $phone : '';
    }

    private function otp_key($phone) {
        return 'avk_otp_' . hash_hmac('sha256', $phone, wp_salt('auth'));
    }

    private function session_from_request($request) {
        $header = (string) $request->get_header('authorization');
        if (!$header && isset($_SERVER['HTTP_AUTHORIZATION'])) $header = (string) $_SERVER['HTTP_AUTHORIZATION'];
        if (!preg_match('/Bearer\\s+([a-f0-9]{64})/i', $header, $m)) {
            return new WP_Error('avk_auth_required', 'نشست ورود معتبر نیست.', array('status' => 401));
        }
        $token = strtolower($m[1]);
        $key = 'avk_phone_session_' . hash_hmac('sha256', $token, wp_salt('auth'));
        $session = get_transient($key);
        if (!is_array($session) || empty($session['uid']) || empty($session['phone'])) {
            return new WP_Error('avk_session_expired', 'اعتبار ورود پایان یافته است؛ دوباره وارد شوید.', array('status' => 401));
        }
        return array($token, $key, $session);
    }

    public function request_otp($request) {
        $phone = $this->phone($request->get_param('phone'));
        if (!$phone) return new WP_Error('avk_phone_invalid', 'شماره موبایل معتبر نیست.', array('status' => 400));

        $key = $this->otp_key($phone);
        $old = get_transient($key);
        if (is_array($old) && !empty($old['sent_at']) && time() - (int) $old['sent_at'] < self::RESEND_WAIT) {
            $remaining = self::RESEND_WAIT - (time() - (int) $old['sent_at']);
            return new WP_Error('avk_otp_cooldown', 'لطفاً ' . $remaining . ' ثانیه دیگر دوباره درخواست دهید.', array('status' => 429));
        }

        $settings = get_option('avk_farazsms_settings', array());
        $api_key = is_array($settings) ? trim((string) ($settings['api_key'] ?? '')) : '';
        $pattern = is_array($settings) ? trim((string) ($settings['pattern_code'] ?? '')) : '';
        $line = is_array($settings) ? trim((string) ($settings['line_number'] ?? '')) : '';
        if (!$api_key || !$pattern || !$line) {
            return new WP_Error('avk_sms_not_configured', 'تنظیمات فراز پیامک در وردپرس کامل نیست.', array('status' => 503));
        }

        try { $code = (string) random_int(100000, 999999); }
        catch (Exception $e) { return new WP_Error('avk_code_error', 'ساخت کد ورود ناموفق بود.', array('status' => 500)); }

        $response = wp_remote_post('https://api.iranpayamak.com/ws/v1/sms/pattern', array(
            'timeout' => 20,
            'headers' => array('Accept' => 'application/json', 'Api-Key' => $api_key, 'Content-Type' => 'application/json'),
            'body' => wp_json_encode(array(
                'code' => $pattern,
                'attributes' => array('code' => $code),
                'recipient' => $phone,
                'line_number' => $line,
                'number_format' => 'english',
            )),
        ));
        if (is_wp_error($response)) return new WP_Error('avk_sms_connection', 'ارتباط با فراز پیامک برقرار نشد.', array('status' => 502));
        $status = (int) wp_remote_retrieve_response_code($response);
        $body = json_decode(wp_remote_retrieve_body($response), true);
        if ($status < 200 || $status >= 300 || !is_array($body) || ($body['status'] ?? '') !== 'success') {
            return new WP_Error('avk_sms_failed', 'ارسال پیامک انجام نشد؛ تنظیمات پترن فراز را بررسی کنید.', array('status' => 502));
        }

        set_transient($key, array('hash' => wp_hash_password($code), 'sent_at' => time(), 'attempts' => 0), self::OTP_TTL);
        return rest_ensure_response(array('success' => true, 'message' => 'کد ورود ارسال شد.', 'resend_after' => self::RESEND_WAIT, 'expires_in' => self::OTP_TTL));
    }

    public function verify_otp($request) {
        $phone = $this->phone($request->get_param('phone'));
        $code = preg_replace('/\\D+/', '', (string) $request->get_param('code'));
        if (!$phone || !preg_match('/^[0-9]{6}$/', $code)) {
            return new WP_Error('avk_otp_invalid_input', 'شماره موبایل یا کد واردشده معتبر نیست.', array('status' => 400));
        }
        $key = $this->otp_key($phone);
        $otp = get_transient($key);
        if (!is_array($otp) || empty($otp['hash'])) return new WP_Error('avk_otp_expired', 'کد منقضی شده یا درخواست نشده است.', array('status' => 400));
        $attempts = (int) ($otp['attempts'] ?? 0);
        if ($attempts >= self::MAX_ATTEMPTS) {
            delete_transient($key);
            return new WP_Error('avk_otp_locked', 'تعداد تلاش‌های مجاز تمام شده است؛ کد جدید درخواست کنید.', array('status' => 429));
        }
        if (!wp_check_password($code, $otp['hash'])) {
            $otp['attempts'] = $attempts + 1;
            set_transient($key, $otp, max(1, self::OTP_TTL - (time() - (int) $otp['sent_at'])));
            return new WP_Error('avk_otp_wrong', 'کد ورود صحیح نیست.', array('status' => 400));
        }
        delete_transient($key);
        try { $token = bin2hex(random_bytes(32)); }
        catch (Exception $e) { return new WP_Error('avk_token_error', 'ساخت نشست ورود ناموفق بود.', array('status' => 500)); }

        $uid = 'phone_' . substr(hash('sha256', $phone), 0, 32);
        $session = array('uid' => $uid, 'phone' => $phone, 'name' => 'کاربر آوای کویر');
        $session_key = 'avk_phone_session_' . hash_hmac('sha256', $token, wp_salt('auth'));
        set_transient($session_key, $session, 30 * DAY_IN_SECONDS);
        return rest_ensure_response(array('success' => true, 'token' => $token, 'user' => array(
            'uid' => $uid, 'phone' => $phone, 'name' => 'کاربر آوای کویر',
            'avatar_url' => '', 'notify_new_tracks' => true, 'notify_bookings' => true,
        )));
    }

    public function me($request) {
        $auth = $this->session_from_request($request);
        if (is_wp_error($auth)) return $auth;
        $session = $auth[2];
        return rest_ensure_response(array('success' => true, 'user' => array(
            'uid' => $session['uid'], 'phone' => $session['phone'],
            'name' => $session['name'] ?? 'کاربر آوای کویر',
            'avatar_url' => '', 'notify_new_tracks' => true, 'notify_bookings' => true,
        )));
    }

    public function logout($request) {
        $auth = $this->session_from_request($request);
        if (is_wp_error($auth)) return $auth;
        delete_transient($auth[1]);
        return rest_ensure_response(array('success' => true));
    }
}
new AVK_Phone_OTP();
