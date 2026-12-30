<?php
/**
 * Plugin Name: Avaye Kavir User Profiles
 * Description: Persistent profile, avatar and notification preferences for Avaye Kavir phone-authenticated users.
 * Version: 1.0.0
 * Author: Avaye Kavir
 * Text Domain: avaye-kavir-user-profiles
 */

if (!defined('ABSPATH')) {
    exit;
}

final class AVK_User_Profiles {
    const OPTION = 'avk_phone_profiles';

    public function __construct() {
        add_action('rest_api_init', array($this, 'register_routes'));
    }

    public function register_routes() {
        register_rest_route('avaye-kavir/v1', '/auth/public-referral', array(
            'methods' => 'POST', 'callback' => array($this, 'record_public_referral'), 'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/admin/public-referrals', array(
            'methods' => 'GET', 'callback' => array($this, 'admin_public_referrals'),
            'permission_callback' => function () { return current_user_can('manage_options'); },
        ));
        register_rest_route('avaye-kavir/v1', '/auth/profile', array(
            array(
                'methods' => WP_REST_Server::READABLE,
                'callback' => array($this, 'get_profile'),
                'permission_callback' => '__return_true',
            ),
            array(
                'methods' => WP_REST_Server::EDITABLE,
                'callback' => array($this, 'update_profile'),
                'permission_callback' => '__return_true',
            ),
        ));
        register_rest_route('avaye-kavir/v1', '/auth/avatar', array(
            array(
                'methods' => 'POST',
                'callback' => array($this, 'upload_avatar'),
                'permission_callback' => '__return_true',
            ),
            array(
                'methods' => 'DELETE',
                'callback' => array($this, 'delete_avatar'),
                'permission_callback' => '__return_true',
            ),
        ));
    }

    private function session(WP_REST_Request $request) {
        $header = (string) $request->get_header('authorization');
        if (!$header && isset($_SERVER['HTTP_AUTHORIZATION'])) {
            $header = (string) $_SERVER['HTTP_AUTHORIZATION'];
        }
        if (!preg_match('/Bearer\s+([a-f0-9]{64})/i', $header, $matches)) {
            return new WP_Error('avk_profile_auth', 'نشست ورود معتبر نیست؛ دوباره وارد حساب شوید.', array('status' => 401));
        }
        $token = strtolower($matches[1]);
        $key = 'avk_phone_session_' . hash_hmac('sha256', $token, wp_salt('auth'));
        $session = get_transient($key);
        if (!is_array($session) || empty($session['uid']) || empty($session['phone'])) {
            return new WP_Error('avk_profile_session_expired', 'اعتبار ورود پایان یافته است؛ دوباره وارد شوید.', array('status' => 401));
        }
        return $session;
    }

    private function profile_key($session) {
        return sanitize_key((string) $session['uid']);
    }

    private function profiles() {
        $profiles = get_option(self::OPTION, array());
        return is_array($profiles) ? $profiles : array();
    }

    /** Create or find a least-privilege WordPress account for a verified phone session. */
    private function ensure_wordpress_user($session, $display_name) {
        $phone = preg_replace('/\\D+/', '', (string) $session['phone']);
        if (!$phone) return 0;

        $username = 'avk_' . substr(hash('sha256', $phone), 0, 24);
        $user = get_user_by('login', $username);
        if (!$user) {
            $user_id = wp_insert_user(array(
                'user_login' => $username,
                'user_pass' => wp_generate_password(48, true, true),
                'display_name' => $display_name ?: 'کاربر آوای کویر',
                'role' => 'subscriber',
            ));
            if (is_wp_error($user_id)) {
                error_log('AVK phone user creation failed: ' . $user_id->get_error_message());
                return 0;
            }
            $user = get_user_by('id', $user_id);
        }
        if (!$user) return 0;

        update_user_meta($user->ID, '_avk_verified_phone', $phone);
        if ($display_name && $user->display_name !== $display_name) {
            wp_update_user(array('ID' => $user->ID, 'display_name' => $display_name));
        }
        return (int) $user->ID;
    }

    private function profile_for($session) {
        $profiles = $this->profiles();
        $key = $this->profile_key($session);
        $saved = isset($profiles[$key]) && is_array($profiles[$key]) ? $profiles[$key] : array();
        $name = (string) ($saved['name'] ?? $session['name'] ?? 'کاربر آوای کویر');
        $wordpress_user_id = $this->ensure_wordpress_user($session, $name);
        if ($wordpress_user_id && (!isset($saved['wordpress_user_id']) || (int) $saved['wordpress_user_id'] !== $wordpress_user_id)) {
            $profiles[$key]['wordpress_user_id'] = $wordpress_user_id;
            update_option(self::OPTION, $profiles, false);
        }
        return array(
            'uid' => (string) $session['uid'],
            'phone' => (string) $session['phone'],
            'name' => $name,
            'avatar_url' => (string) ($saved['avatar_url'] ?? ''),
            'notify_new_tracks' => isset($saved['notify_new_tracks']) ? (bool) $saved['notify_new_tracks'] : true,
            'notify_bookings' => isset($saved['notify_bookings']) ? (bool) $saved['notify_bookings'] : true,
        );
    }

    public function record_public_referral(WP_REST_Request $request) {
        $session = $this->session($request);
        if (is_wp_error($session)) return $session;
        $code = strtoupper(sanitize_text_field((string) $request->get_param('code')));
        if ($code !== 'AVAYEKVR') return new WP_Error('avk_public_referral_invalid', 'کد عمومی آوای کویر معتبر نیست.', array('status' => 400));
        $key = sanitize_key((string) $session['uid']);
        $entries = get_option('avk_public_referral_signups', array());
        if (!is_array($entries)) $entries = array();
        if (isset($entries[$key])) return rest_ensure_response(array('success' => true, 'already_recorded' => true));
        $profile = $this->profile_for($session);
        $entries[$key] = array('uid' => (string) $session['uid'], 'name' => (string) $profile['name'],
            'phone' => (string) $session['phone'], 'created_at' => current_time('mysql'));
        update_option('avk_public_referral_signups', $entries, false);
        $saved = get_option('avk_public_referral_signups', array());
        if (!isset($saved[$key])) return new WP_Error('avk_public_referral_save', 'ثبت کد عمومی انجام نشد؛ دوباره تلاش کنید.', array('status' => 500));
        return rest_ensure_response(array('success' => true, 'message' => 'کد عمومی آوای کویر ثبت شد.'));
    }

    public function admin_public_referrals(WP_REST_Request $request) {
        if (!current_user_can('manage_options')) return new WP_Error('avk_public_referral_forbidden', 'دسترسی مدیر لازم است.', array('status' => 403));
        $entries = get_option('avk_public_referral_signups', array());
        if (!is_array($entries)) $entries = array();
        $items = array_values($entries);
        usort($items, function ($a, $b) { return strcmp((string) ($b['created_at'] ?? ''), (string) ($a['created_at'] ?? '')); });
        return rest_ensure_response(array('success' => true, 'code' => 'AVAYEKVR', 'total' => count($items), 'items' => $items));
    }

    public function get_profile(WP_REST_Request $request) {
        $session = $this->session($request);
        if (is_wp_error($session)) return $session;
        return rest_ensure_response(array('success' => true, 'user' => $this->profile_for($session)));
    }

    public function update_profile(WP_REST_Request $request) {
        $session = $this->session($request);
        if (is_wp_error($session)) return $session;

        $current = $this->profile_for($session);
        $name = $request->get_param('name');
        if ($name !== null) {
            $name = sanitize_text_field(wp_unslash($name));
            $length = function_exists('mb_strlen') ? mb_strlen($name) : strlen($name);
            if ($length < 2 || $length > 40) {
                return new WP_Error('avk_profile_name', 'نام باید بین ۲ تا ۴۰ نویسه باشد.', array('status' => 400));
            }
            $current['name'] = $name;
        }

        foreach (array('notify_new_tracks', 'notify_bookings') as $field) {
            $value = $request->get_param($field);
            if ($value !== null) {
                $current[$field] = rest_sanitize_boolean($value);
            }
        }

        $profiles = $this->profiles();
        $profiles[$this->profile_key($session)] = array(
            'name' => $current['name'],
            'avatar_url' => $current['avatar_url'],
            'notify_new_tracks' => $current['notify_new_tracks'],
            'notify_bookings' => $current['notify_bookings'],
            'updated_at' => time(),
        );
        update_option(self::OPTION, $profiles, false);
        return rest_ensure_response(array('success' => true, 'user' => $current));
    }

    public function upload_avatar(WP_REST_Request $request) {
        $session = $this->session($request);
        if (is_wp_error($session)) return $session;
        $files = $request->get_file_params();
        if (empty($files['avatar']) || !is_array($files['avatar'])) {
            return new WP_Error('avk_avatar_missing', 'فایل تصویر انتخاب نشده است.', array('status' => 400));
        }
        $file = $files['avatar'];
        if (!empty($file['error'])) {
            return new WP_Error('avk_avatar_upload', 'بارگذاری تصویر انجام نشد.', array('status' => 400));
        }
        if (empty($file['size']) || (int) $file['size'] > 3 * MB_IN_BYTES) {
            return new WP_Error('avk_avatar_size', 'حجم تصویر باید حداکثر ۳ مگابایت باشد.', array('status' => 400));
        }

        require_once ABSPATH . 'wp-admin/includes/file.php';
        $overrides = array(
            'test_form' => false,
            'mimes' => array(
                'jpg|jpeg|jpe' => 'image/jpeg',
                'png' => 'image/png',
                'webp' => 'image/webp',
            ),
        );
        $checked = wp_check_filetype_and_ext($file['tmp_name'], $file['name'], $overrides['mimes']);
        if (empty($checked['type']) || strpos($checked['type'], 'image/') !== 0) {
            return new WP_Error('avk_avatar_type', 'فقط تصویر JPG، PNG یا WebP مجاز است.', array('status' => 400));
        }
        $uploaded = wp_handle_upload($file, $overrides);
        if (isset($uploaded['error'])) {
            return new WP_Error('avk_avatar_upload', sanitize_text_field($uploaded['error']), array('status' => 400));
        }

        $current = $this->profile_for($session);
        $current['avatar_url'] = esc_url_raw($uploaded['url']);
        $profiles = $this->profiles();
        $profiles[$this->profile_key($session)] = array(
            'name' => $current['name'],
            'avatar_url' => $current['avatar_url'],
            'notify_new_tracks' => $current['notify_new_tracks'],
            'notify_bookings' => $current['notify_bookings'],
            'updated_at' => time(),
        );
        update_option(self::OPTION, $profiles, false);
        return rest_ensure_response(array('success' => true, 'user' => $current));
    }

    public function delete_avatar(WP_REST_Request $request) {
        $session = $this->session($request);
        if (is_wp_error($session)) return $session;
        $current = $this->profile_for($session);
        $current['avatar_url'] = '';
        $profiles = $this->profiles();
        $profiles[$this->profile_key($session)] = array(
            'name' => $current['name'],
            'avatar_url' => '',
            'notify_new_tracks' => $current['notify_new_tracks'],
            'notify_bookings' => $current['notify_bookings'],
            'updated_at' => time(),
        );
        update_option(self::OPTION, $profiles, false);
        return rest_ensure_response(array('success' => true, 'user' => $current));
    }
}

new AVK_User_Profiles();
