<?php
/**
 * Authenticated mobile API for Avaye Kavir Music.
 * This file is loaded by the main plugin; it does not change public catalog routes.
 */

if (!defined('ABSPATH')) {
    exit;
}

final class AVK_Mobile_Music_API {
    const ROLE = 'avk_music_uploader';
    const TOKEN_META = '_avk_mobile_token_hash';
    const TOKEN_EXPIRY_META = '_avk_mobile_token_expiry';
    const UPLOAD_META = '_avk_can_upload_tracks';

    public function __construct() {
        add_action('init', array($this, 'register_role'));
        add_action('rest_api_init', array($this, 'register_routes'));
    }

    public function register_role() {
        if (!get_role(self::ROLE)) {
            add_role(self::ROLE, 'بارگذار موسیقی آوای کویر', array('read' => true));
        }
    }

    public function register_routes() {
        register_rest_route('avaye-kavir/v1', '/mobile/login', array(
            'methods' => WP_REST_Server::CREATABLE,
            'callback' => array($this, 'login'),
            'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/mobile/logout', array(
            'methods' => WP_REST_Server::CREATABLE,
            'callback' => array($this, 'logout'),
            'permission_callback' => array($this, 'authenticate'),
        ));
        register_rest_route('avaye-kavir/v1', '/mobile/me', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'me'),
            'permission_callback' => array($this, 'authenticate'),
        ));
        register_rest_route('avaye-kavir/v1', '/mobile/users', array(
            array(
                'methods' => WP_REST_Server::READABLE,
                'callback' => array($this, 'list_users'),
                'permission_callback' => array($this, 'authenticate_admin'),
            ),
            array(
                'methods' => WP_REST_Server::CREATABLE,
                'callback' => array($this, 'create_user'),
                'permission_callback' => array($this, 'authenticate_admin'),
            ),
        ));
        register_rest_route('avaye-kavir/v1', '/mobile/users/(?P<id>\d+)/permission', array(
            'methods' => WP_REST_Server::CREATABLE,
            'callback' => array($this, 'set_user_permission'),
            'permission_callback' => array($this, 'authenticate_admin'),
        ));
        register_rest_route('avaye-kavir/v1', '/mobile/songs', array(
            'methods' => WP_REST_Server::CREATABLE,
            'callback' => array($this, 'upload_song'),
            'permission_callback' => array($this, 'authenticate_uploader'),
        ));
    }

    private function current_token_user($request) {
        $header = $request->get_header('authorization');
        if (!$header || !preg_match('/^Bearer\s+([a-f0-9]{64})$/i', trim($header), $matches)) {
            return new WP_Error('avk_auth_required', 'برای ادامه وارد حساب کاربری شوید.', array('status' => 401));
        }

        $hash = hash('sha256', strtolower($matches[1]));
        $users = get_users(array(
            'meta_key' => self::TOKEN_META,
            'meta_value' => $hash,
            'number' => 1,
            'count_total' => false,
        ));
        if (!$users) {
            return new WP_Error('avk_invalid_token', 'نشست ورود معتبر نیست؛ دوباره وارد شوید.', array('status' => 401));
        }

        $user = $users[0];
        $expires = (int) get_user_meta($user->ID, self::TOKEN_EXPIRY_META, true);
        if ($expires < time()) {
            delete_user_meta($user->ID, self::TOKEN_META);
            delete_user_meta($user->ID, self::TOKEN_EXPIRY_META);
            return new WP_Error('avk_expired_token', 'زمان ورود پایان یافته است؛ دوباره وارد شوید.', array('status' => 401));
        }

        wp_set_current_user($user->ID);
        return $user;
    }

    public function authenticate($request) {
        $user = $this->current_token_user($request);
        return is_wp_error($user) ? $user : true;
    }

    public function authenticate_admin($request) {
        $user = $this->current_token_user($request);
        if (is_wp_error($user)) {
            return $user;
        }
        if (!user_can($user, 'manage_options')) {
            return new WP_Error('avk_admin_required', 'فقط مدیر می‌تواند حساب‌ها را مدیریت کند.', array('status' => 403));
        }
        return true;
    }

    public function authenticate_uploader($request) {
        $user = $this->current_token_user($request);
        if (is_wp_error($user)) {
            return $user;
        }
        $allowed = user_can($user, 'manage_options') || get_user_meta($user->ID, self::UPLOAD_META, true) === '1';
        if (!$allowed) {
            return new WP_Error('avk_upload_forbidden', 'حساب شما اجازه افزودن آهنگ ندارد.', array('status' => 403));
        }
        return true;
    }

    public function login($request) {
        $username = sanitize_user((string) $request->get_param('username'));
        $password = (string) $request->get_param('password');
        if ($username === '' || $password === '') {
            return new WP_Error('avk_missing_credentials', 'نام کاربری و رمز عبور را وارد کنید.', array('status' => 400));
        }

        $remote = isset($_SERVER['REMOTE_ADDR']) ? (string) $_SERVER['REMOTE_ADDR'] : 'unknown';
        $attempt_key = 'avk_login_' . md5(strtolower($username) . '|' . $remote);
        $attempts = (int) get_transient($attempt_key);
        if ($attempts >= 10) {
            return new WP_Error('avk_login_limited', 'تعداد تلاش‌های ورود زیاد است؛ ۱۵ دقیقه دیگر دوباره تلاش کنید.', array('status' => 429));
        }

        $user = get_user_by('login', $username);
        if (!$user || !wp_check_password($password, $user->user_pass, $user->ID)) {
            set_transient($attempt_key, $attempts + 1, 15 * MINUTE_IN_SECONDS);
            return new WP_Error('avk_bad_credentials', 'نام کاربری یا رمز عبور اشتباه است.', array('status' => 401));
        }
        delete_transient($attempt_key);

        $is_admin = user_can($user, 'manage_options');
        $can_upload = $is_admin || get_user_meta($user->ID, self::UPLOAD_META, true) === '1';
        if (!$is_admin && (!$can_upload || !in_array(self::ROLE, (array) $user->roles, true))) {
            return new WP_Error('avk_account_disabled', 'این حساب اجازه ورود به بخش بارگذاری را ندارد.', array('status' => 403));
        }

        try {
            $token = bin2hex(random_bytes(32));
        } catch (Exception $e) {
            return new WP_Error('avk_token_error', 'ساخت نشست امن ناموفق بود.', array('status' => 500));
        }

        update_user_meta($user->ID, self::TOKEN_META, hash('sha256', $token));
        update_user_meta($user->ID, self::TOKEN_EXPIRY_META, time() + (30 * DAY_IN_SECONDS));

        return rest_ensure_response(array(
            'success' => true,
            'token' => $token,
            'user' => $this->user_payload($user),
        ));
    }

    public function logout($request) {
        $user_id = get_current_user_id();
        delete_user_meta($user_id, self::TOKEN_META);
        delete_user_meta($user_id, self::TOKEN_EXPIRY_META);
        return rest_ensure_response(array('success' => true));
    }

    public function me($request) {
        return rest_ensure_response(array('success' => true, 'user' => $this->user_payload(wp_get_current_user())));
    }

    private function user_payload($user) {
        $admin = user_can($user, 'manage_options');
        return array(
            'id' => (int) $user->ID,
            'name' => (string) ($user->display_name ?: $user->user_login),
            'username' => (string) $user->user_login,
            'is_admin' => $admin,
            'can_upload' => $admin || get_user_meta($user->ID, self::UPLOAD_META, true) === '1',
        );
    }

    public function list_users($request) {
        $users = get_users(array('role' => self::ROLE, 'orderby' => 'registered', 'order' => 'DESC'));
        return rest_ensure_response(array(
            'success' => true,
            'users' => array_map(function($user) {
                $payload = $this->user_payload($user);
                $payload['enabled'] = get_user_meta($user->ID, self::UPLOAD_META, true) === '1';
                return $payload;
            }, $users),
        ));
    }

    public function create_user($request) {
        $name = sanitize_text_field((string) $request->get_param('name'));
        $username = sanitize_user((string) $request->get_param('username'), true);
        $password = (string) $request->get_param('password');

        if ($name === '' || $username === '' || strlen($password) < 10) {
            return new WP_Error('avk_invalid_user', 'نام، نام کاربری و رمز حداقل ۱۰ کاراکتری لازم است.', array('status' => 400));
        }
        if (username_exists($username)) {
            return new WP_Error('avk_username_exists', 'این نام کاربری قبلاً ثبت شده است.', array('status' => 409));
        }

        $email = sanitize_email((string) $request->get_param('email'));
        if (!$email) {
            $email = $username . '@accounts.avakv.ir';
        }
        if (email_exists($email)) {
            return new WP_Error('avk_email_exists', 'این ایمیل قبلاً استفاده شده است.', array('status' => 409));
        }

        $user_id = wp_insert_user(array(
            'user_login' => $username,
            'user_pass' => $password,
            'user_email' => $email,
            'display_name' => $name,
            'role' => self::ROLE,
        ));
        if (is_wp_error($user_id)) {
            return $user_id;
        }

        update_user_meta($user_id, self::UPLOAD_META, '1');
        return new WP_REST_Response(array(
            'success' => true,
            'user' => $this->user_payload(get_user_by('id', $user_id)),
        ), 201);
    }

    public function set_user_permission($request) {
        $user = get_user_by('id', (int) $request['id']);
        if (!$user || !in_array(self::ROLE, (array) $user->roles, true)) {
            return new WP_Error('avk_user_not_found', 'حساب کاربری پیدا نشد.', array('status' => 404));
        }
        $enabled = rest_sanitize_boolean($request->get_param('enabled'));
        update_user_meta($user->ID, self::UPLOAD_META, $enabled ? '1' : '0');
        delete_user_meta($user->ID, self::TOKEN_META);
        delete_user_meta($user->ID, self::TOKEN_EXPIRY_META);

        return rest_ensure_response(array(
            'success' => true,
            'user' => array_merge($this->user_payload($user), array('enabled' => $enabled)),
        ));
    }

    public function upload_song($request) {
        $title = sanitize_text_field((string) $request->get_param('title'));
        $artist = sanitize_text_field((string) $request->get_param('artist'));
        $album = sanitize_text_field((string) $request->get_param('album'));
        $duration = sanitize_text_field((string) $request->get_param('duration'));

        if ($title === '' || $artist === '') {
            return new WP_Error('avk_song_fields', 'نام آهنگ و نام خواننده الزامی است.', array('status' => 400));
        }
        if (empty($_FILES['audio']) || !is_array($_FILES['audio'])) {
            return new WP_Error('avk_audio_missing', 'فایل MP3 را انتخاب کنید.', array('status' => 400));
        }

        $file = $_FILES['audio'];
        if (!empty($file['error'])) {
            return new WP_Error('avk_upload_error', 'بارگذاری فایل ناموفق بود.', array('status' => 400));
        }
        if ((int) $file['size'] > 30 * 1024 * 1024) {
            return new WP_Error('avk_file_too_large', 'حجم آهنگ نباید بیشتر از ۳۰ مگابایت باشد.', array('status' => 413));
        }
        $type = wp_check_filetype_and_ext($file['tmp_name'], $file['name']);
        if (strtolower(pathinfo($file['name'], PATHINFO_EXTENSION)) !== 'mp3' ||
            (!empty($type['type']) && $type['type'] !== 'audio/mpeg')) {
            return new WP_Error('avk_invalid_audio', 'فقط فایل صوتی MP3 قابل بارگذاری است.', array('status' => 415));
        }

        require_once ABSPATH . 'wp-admin/includes/file.php';
        $upload = wp_handle_upload($file, array(
            'test_form' => false,
            'mimes' => array('mp3' => 'audio/mpeg'),
        ));
        if (isset($upload['error'])) {
            return new WP_Error('avk_upload_error', sanitize_text_field($upload['error']), array('status' => 500));
        }

        $post_id = wp_insert_post(array(
            'post_type' => 'avk_track',
            'post_status' => 'publish',
            'post_title' => $title,
            'post_author' => get_current_user_id(),
        ), true);
        if (is_wp_error($post_id)) {
            if (!empty($upload['file']) && file_exists($upload['file'])) {
                unlink($upload['file']);
            }
            return $post_id;
        }

        update_post_meta($post_id, '_avk_artist', $artist);
        update_post_meta($post_id, '_avk_album', $album);
        update_post_meta($post_id, '_avk_duration', $duration);
        update_post_meta($post_id, '_avk_audio_url', esc_url_raw($upload['url']));

        return new WP_REST_Response(array(
            'success' => true,
            'message' => 'آهنگ با موفقیت منتشر شد.',
            'track' => array(
                'id' => (string) $post_id,
                'title' => $title,
                'artist' => $artist,
                'album' => $album,
                'duration' => $duration,
                'audio_url' => esc_url_raw($upload['url']),
            ),
        ), 201);
    }
}

new AVK_Mobile_Music_API();
