<?php
/**
 * Plugin Name: Avaye Kavir Music Library
 * Description: Music, video, booking and manager APIs for the Avaye Kavir Android app.
 * Version: 1.4.1
 * Author: Avaye Kavir
 * Text Domain: avaye-kavir
 */

if (!defined('ABSPATH')) {
    exit;
}

final class Avaye_Kavir_Music_Library {
    const POST_TYPE = 'avk_track';
    const VIDEO_POST_TYPE = 'avk_video';
    const BOOKING_POST_TYPE = 'avk_booking';
    const NONCE_ACTION = 'avk_save_track';
    const NONCE_NAME = 'avk_track_nonce';

    public function __construct() {
        add_action('init', array($this, 'register_post_type'));
        add_action('init', array($this, 'register_comment_post_type'));
        add_action('admin_enqueue_scripts', array($this, 'enqueue_track_media')); 
        add_filter('the_content', array($this, 'append_home_music_catalog'));
        add_action('init', array($this, 'register_video_post_type'));
        add_action('init', array($this, 'register_booking_post_type'));
        add_action('add_meta_boxes', array($this, 'add_meta_boxes'));
        add_action('save_post_' . self::POST_TYPE, array($this, 'save_track'), 10, 2);
        add_action('add_meta_boxes', array($this, 'add_video_meta_boxes'));
        add_action('save_post_' . self::VIDEO_POST_TYPE, array($this, 'save_video'), 10, 2);
        add_action('rest_api_init', array($this, 'register_routes'));
        add_action('admin_menu', array($this, 'register_farazsms_settings_page'));
        add_action('admin_init', array($this, 'register_farazsms_settings'));
        add_action('admin_post_avk_farazsms_test', array($this, 'handle_farazsms_test_send'));

    }

    /**
     * Send a Firebase Cloud Messaging notification when a track is first published.
     * The service-account JSON must live outside the public web root. Define
     * AVK_FIREBASE_SERVICE_ACCOUNT_PATH in wp-config.php with its absolute path.
     */
    public function maybe_notify_new_track($post_id) {
        $post = get_post($post_id);
        if (!($post instanceof WP_Post) || $post->post_type !== self::POST_TYPE || $post->post_status !== 'publish') {
            return;
        }
        if (get_post_meta($post_id, '_avk_fcm_notified', true)) {
            return;
        }
        if (!get_post_meta($post_id, '_avk_audio_url', true)) {
            return;
        }
        if ($this->send_new_release_notification($post)) {
            update_post_meta($post_id, '_avk_fcm_notified', '1');
        }
    }

    private function avk_base64url($value) {
        return rtrim(strtr(base64_encode($value), '+/', '-_'), '=');
    }

    private function avk_firebase_access_token($service_account) {
        $cached = get_transient('avk_fcm_access_token');
        if (is_array($cached) && !empty($cached['token'])) {
            return $cached['token'];
        }
        if (empty($service_account['client_email']) || empty($service_account['private_key'])) {
            return new WP_Error('avk_fcm_credentials', 'Firebase service-account credentials are incomplete.');
        }
        $now = time();
        $header = $this->avk_base64url(wp_json_encode(array('alg' => 'RS256', 'typ' => 'JWT')));
        $claims = $this->avk_base64url(wp_json_encode(array(
            'iss' => $service_account['client_email'],
            'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
            'aud' => 'https://oauth2.googleapis.com/token',
            'iat' => $now,
            'exp' => $now + 3600,
        )));
        $unsigned = $header . '.' . $claims;
        $signature = '';
        $key = openssl_pkey_get_private($service_account['private_key']);
        if (!$key || !openssl_sign($unsigned, $signature, $key, OPENSSL_ALGO_SHA256)) {
            return new WP_Error('avk_fcm_signing', 'Could not sign Firebase authentication request.');
        }
        $assertion = $unsigned . '.' . $this->avk_base64url($signature);
        $response = wp_remote_post('https://oauth2.googleapis.com/token', array(
            'timeout' => 20,
            'headers' => array('Content-Type' => 'application/x-www-form-urlencoded'),
            'body' => array(
                'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                'assertion' => $assertion,
            ),
        ));
        if (is_wp_error($response)) {
            return $response;
        }
        $body = json_decode(wp_remote_retrieve_body($response), true);
        $token = is_array($body) ? (string) ($body['access_token'] ?? '') : '';
        if (!$token) {
            return new WP_Error('avk_fcm_token', 'Firebase did not return an access token.');
        }
        set_transient('avk_fcm_access_token', array('token' => $token), 3300);
        return $token;
    }

    private function send_new_release_notification($post) {
        if (!defined('AVK_FIREBASE_SERVICE_ACCOUNT_PATH') || !is_readable(AVK_FIREBASE_SERVICE_ACCOUNT_PATH)) {
            error_log('Avaye Kavir FCM: service-account file is missing or unreadable.');
            return false;
        }
        $service_account = json_decode(file_get_contents(AVK_FIREBASE_SERVICE_ACCOUNT_PATH), true);
        if (!is_array($service_account) || empty($service_account['project_id'])) {
            error_log('Avaye Kavir FCM: service-account JSON is invalid or has no project_id.');
            return false;
        }
        $token = $this->avk_firebase_access_token($service_account);
        if (is_wp_error($token)) {
            error_log('Avaye Kavir FCM: ' . $token->get_error_message());
            return false;
        }
        $title = sanitize_text_field(get_the_title($post));
        $artist = sanitize_text_field((string) get_post_meta($post->ID, '_avk_artist', true));
        $body = $artist ? 'آهنگ تازه از ' . $artist : 'یک آهنگ تازه به کتابخانه اضافه شد.';
        $url = 'https://fcm.googleapis.com/v1/projects/' . rawurlencode($service_account['project_id']) . '/messages:send';
        $response = wp_remote_post($url, array(
            'timeout' => 20,
            'headers' => array(
                'Authorization' => 'Bearer ' . $token,
                'Content-Type' => 'application/json',
            ),
            'body' => wp_json_encode(array(
                'message' => array(
                    'topic' => 'avaye-kavir-new-releases',
                    'notification' => array('title' => $title, 'body' => $body),
                    'data' => array('type' => 'new_release', 'track_id' => (string) $post->ID),
                    'android' => array('priority' => 'high'),
                ),
            )),
        ));
        if (is_wp_error($response)) {
            error_log('Avaye Kavir FCM: ' . $response->get_error_message());
            return false;
        }
        $status = wp_remote_retrieve_response_code($response);
        if ($status < 200 || $status >= 300) {
            error_log('Avaye Kavir FCM: notification delivery failed. HTTP ' . $status . ' ' . wp_remote_retrieve_body($response));
            return false;
        }
        return true;
    }


    /**
     * Faraz SMS credentials are stored server-side in WordPress options.
     * The API key is never exposed to the Android application or public REST responses.
     */
    public function register_farazsms_settings_page() {
        add_options_page(
            'تنظیمات پیامک آوای کویر',
            'پیامک آوای کویر',
            'manage_options',
            'avk-farazsms',
            array($this, 'render_farazsms_settings_page')
        );
    }

    public function register_farazsms_settings() {
        register_setting('avk_farazsms_group', 'avk_farazsms_settings', array(
            'type' => 'array',
            'sanitize_callback' => array($this, 'sanitize_farazsms_settings'),
            'default' => array(),
        ));
    }

    public function sanitize_farazsms_settings($input) {
        $old = get_option('avk_farazsms_settings', array());
        if (!is_array($old)) $old = array();
        $input = is_array($input) ? $input : array();
        $api_key = isset($input['api_key']) ? trim(sanitize_text_field($input['api_key'])) : '';
        return array(
            'api_key' => $api_key !== '' ? $api_key : (string) ($old['api_key'] ?? ''),
            'pattern_code' => sanitize_text_field((string) ($input['pattern_code'] ?? ($old['pattern_code'] ?? 'obTvRPSFbQ'))),
            'line_number' => sanitize_text_field((string) ($input['line_number'] ?? ($old['line_number'] ?? '90008361'))),
        );
    }

    public function render_farazsms_settings_page() {
        if (!current_user_can('manage_options')) return;
        $settings = get_option('avk_farazsms_settings', array());
        if (!is_array($settings)) $settings = array();
        ?>
        <div class="wrap" dir="rtl">
            <h1>تنظیمات پیامک آوای کویر</h1>
            <p>اطلاعات فراز اس‌ام‌اس فقط روی سرور ذخیره می‌شود و در اپلیکیشن نمایش داده نمی‌شود.</p>
            <form method="post" action="options.php">
                <?php settings_fields('avk_farazsms_group'); ?>
                <table class="form-table" role="presentation">
                    <tr>
                        <th scope="row"><label for="avk_farazsms_api_key">کلید API فراز اس‌ام‌اس</label></th>
                        <td>
                            <input type="password" id="avk_farazsms_api_key" name="avk_farazsms_settings[api_key]" class="regular-text" autocomplete="new-password" value="" />
                            <p class="description"><?php echo !empty($settings['api_key']) ? 'کلید قبلاً ذخیره شده است؛ برای حفظ آن این کادر را خالی بگذارید.' : 'کلید API ساخته‌شده در پنل فراز اس‌ام‌اس را وارد کنید.'; ?></p>
                        </td>
                    </tr>
                    <tr>
                        <th scope="row"><label for="avk_farazsms_pattern_code">کد پترن</label></th>
                        <td><input type="text" id="avk_farazsms_pattern_code" name="avk_farazsms_settings[pattern_code]" class="regular-text" value="<?php echo esc_attr($settings['pattern_code'] ?? 'obTvRPSFbQ'); ?>" /></td>
                    </tr>
                    <tr>
                        <th scope="row"><label for="avk_farazsms_line_number">خط ارسال</label></th>
                        <td><input type="text" id="avk_farazsms_line_number" name="avk_farazsms_settings[line_number]" class="regular-text" value="<?php echo esc_attr($settings['line_number'] ?? '90008361'); ?>" /></td>
                    </tr>
                </table>
                <?php submit_button('ذخیره تنظیمات پیامک'); ?>
            </form>
            <?php
            if (isset($_GET['avk_sms_test'])) {
                $state = sanitize_key(wp_unslash($_GET['avk_sms_test']));
                $messages = array(
                    'sent' => 'درخواست پیامک آزمایشی به فراز اس‌ام‌اس ارسال شد؛ دریافت پیامک را بررسی کنید.',
                    'invalid' => 'تنظیمات یا شماره موبایل معتبر نیست.',
                    'connection_error' => 'ارتباط با سرویس فراز اس‌ام‌اس برقرار نشد.',
                    'failed' => 'ارسال پذیرفته نشد؛ کد پترن و نام متغیر را بررسی کنید.',
                );
                if (isset($messages[$state])) echo '<div class="notice notice-' . ($state === 'sent' ? 'success' : 'error') . '"><p>' . esc_html($messages[$state]) . '</p></div>';
            }
            ?>
            <hr /><h2>ارسال پیامک آزمایشی</h2>
            <p>پس از ذخیره تنظیمات، شماره موبایل خود را وارد کنید. مقدار آزمایشی متغیر code برابر ۱۲۳۴ است.</p>
            <form method="post" action="<?php echo esc_url(admin_url('admin-post.php')); ?>">
                <input type="hidden" name="action" value="avk_farazsms_test" />
                <?php wp_nonce_field('avk_farazsms_test_send'); ?>
                <input type="tel" name="test_phone" class="regular-text" placeholder="09123456789" dir="ltr" required pattern="09[0-9]{9}" />
                <?php submit_button('ارسال پیامک آزمایشی', 'secondary', 'submit', false); ?>
            </form>
            </form>
        </div>
        <?php
    }


    public function handle_farazsms_test_send() {
        if (!current_user_can('manage_options')) wp_die('دسترسی غیرمجاز');
        check_admin_referer('avk_farazsms_test_send');
        $settings = get_option('avk_farazsms_settings', array());
        $phone = isset($_POST['test_phone']) ? preg_replace('/[^0-9]/', '', wp_unslash($_POST['test_phone'])) : '';
        $redirect = admin_url('options-general.php?page=avk-farazsms');
        if (empty($settings['api_key']) || empty($settings['pattern_code']) || empty($settings['line_number']) || !preg_match('/^09[0-9]{9}$/', $phone)) {
            wp_safe_redirect(add_query_arg('avk_sms_test', 'invalid', $redirect)); exit;
        }
        $response = wp_remote_post('https://api.iranpayamak.com/ws/v1/sms/pattern', array(
            'timeout' => 20,
            'headers' => array('Accept' => 'application/json', 'Api-Key' => $settings['api_key'], 'Content-Type' => 'application/json'),
            'body' => wp_json_encode(array(
                'code' => $settings['pattern_code'],
                'attributes' => array('code' => '1234'),
                'recipient' => $phone,
                'line_number' => $settings['line_number'],
                'number_format' => 'english',
            )),
        ));
        if (is_wp_error($response)) {
            wp_safe_redirect(add_query_arg('avk_sms_test', 'connection_error', $redirect)); exit;
        }
        $status = (int) wp_remote_retrieve_response_code($response);
        $body = json_decode(wp_remote_retrieve_body($response), true);
        $ok = $status >= 200 && $status < 300 && is_array($body) && (($body['status'] ?? '') === 'success');
        wp_safe_redirect(add_query_arg('avk_sms_test', $ok ? 'sent' : 'failed', $redirect)); exit;
    }

    public function register_post_type() {
        $labels = array(
            'name' => 'آهنگ‌های آوای کویر',
            'singular_name' => 'آهنگ',
            'add_new' => 'افزودن آهنگ',
            'add_new_item' => 'افزودن آهنگ جدید',
            'edit_item' => 'ویرایش آهنگ',
            'new_item' => 'آهنگ جدید',
            'view_item' => 'نمایش آهنگ',
            'search_items' => 'جستجوی آهنگ‌ها',
            'not_found' => 'آهنگی پیدا نشد',
            'menu_name' => 'کتابخانه موسیقی',
        );

        register_post_type(self::POST_TYPE, array(
            'labels' => $labels,
            'public' => false,
            'show_ui' => true,
            'show_in_menu' => true,
            'menu_icon' => 'dashicons-format-audio',
            'supports' => array('title', 'thumbnail'),
            'has_archive' => false,
            'show_in_rest' => false,
        ));
    }

    public function add_meta_boxes() {
        add_meta_box(
            'avk_track_details',
            'اطلاعات آهنگ',
            array($this, 'render_meta_box'),
            self::POST_TYPE,
            'normal',
            'high'
        );
    }

    public function enqueue_track_media($hook) {
        $screen = function_exists('get_current_screen') ? get_current_screen() : null;
        if (!$screen || $screen->post_type !== self::POST_TYPE || !in_array($hook, array('post.php', 'post-new.php'), true)) {
            return;
        }
        wp_enqueue_media();
        wp_enqueue_script('jquery');
        wp_add_inline_script('jquery', "
            jQuery(function($) {
                $(document).on('click', '#avk_select_audio', function(e) {
                    e.preventDefault();
                    var picker = wp.media({
                        title: 'انتخاب فایل آهنگ',
                        button: { text: 'استفاده از این آهنگ' },
                        library: { type: 'audio' },
                        multiple: false
                    });
                    picker.on('select', function() {
                        var file = picker.state().get('selection').first().toJSON();
                        $('#avk_audio_url').val(file.url).trigger('change');
                    });
                    picker.open();
                });
            });
        ");
    }

    public function render_meta_box($post) {
        wp_nonce_field(self::NONCE_ACTION, self::NONCE_NAME);
        $artist = get_post_meta($post->ID, '_avk_artist', true);
        $album = get_post_meta($post->ID, '_avk_album', true);
        $duration = get_post_meta($post->ID, '_avk_duration', true);
        $audio_url = get_post_meta($post->ID, '_avk_audio_url', true);
        $lyrics = get_post_meta($post->ID, '_avk_lyrics', true);
        $is_new_track = ($post->post_status === 'auto-draft');
        $keyboard = get_post_meta($post->ID, '_avk_keyboard_player', true);
        $percussion = get_post_meta($post->ID, '_avk_percussion_player', true);
        $drums = get_post_meta($post->ID, '_avk_drums_player', true);
        $sound = get_post_meta($post->ID, '_avk_sound_engineer', true);
        if ($is_new_track) {
            $keyboard = $keyboard !== '' ? $keyboard : 'محمد صادق ناجی';
            $percussion = $percussion !== '' ? $percussion : 'علی اصغر خاکزاد';
            $drums = $drums !== '' ? $drums : 'مهدی توکل';
            $sound = $sound !== '' ? $sound : 'محسن فتاحی';
        }
        ?>
        <p><label for="avk_artist">نام خواننده</label><br>
        <input class="widefat" id="avk_artist" name="avk_artist" type="text" value="<?php echo esc_attr($artist); ?>"></p>
        <p><label for="avk_album">نام آلبوم</label><br>
        <input class="widefat" id="avk_album" name="avk_album" type="text" value="<?php echo esc_attr($album); ?>"></p>
        <p><label for="avk_duration">مدت آهنگ (مثلاً ۴:۲۸)</label><br>
        <input class="widefat" id="avk_duration" name="avk_duration" type="text" value="<?php echo esc_attr($duration); ?>"></p>
        <p><label for="avk_audio_url">فایل آهنگ (MP3)</label><br>
        <input class="widefat" id="avk_audio_url" name="avk_audio_url" type="url" value="<?php echo esc_url($audio_url); ?>" placeholder="آدرس فایل MP3">
        <button type="button" class="button button-secondary" id="avk_select_audio" style="margin-top:8px">انتخاب فایل از کتابخانه رسانه</button></p>
        <hr>
        <p><label for="avk_keyboard_player">نوازنده کیبورد</label><br>
        <input class="widefat" id="avk_keyboard_player" name="avk_keyboard_player" type="text" value="<?php echo esc_attr($keyboard); ?>"></p>
        <p><label for="avk_percussion_player">نوازنده پرکاشن</label><br>
        <input class="widefat" id="avk_percussion_player" name="avk_percussion_player" type="text" value="<?php echo esc_attr($percussion); ?>"></p>
        <p><label for="avk_drums_player">نوازنده ضرب و تمپو</label><br>
        <input class="widefat" id="avk_drums_player" name="avk_drums_player" type="text" value="<?php echo esc_attr($drums); ?>"></p>
        <p><label for="avk_sound_engineer">صدابردار و تنظیم صدا</label><br>
        <input class="widefat" id="avk_sound_engineer" name="avk_sound_engineer" type="text" value="<?php echo esc_attr($sound); ?>"></p>
        <p><label for="avk_lyrics">متن ترانه</label><br><textarea class="widefat" rows="8" id="avk_lyrics" name="avk_lyrics"><?php echo esc_textarea($lyrics); ?></textarea></p>
        <p class="description">می‌توانید فایل را از کتابخانه رسانه انتخاب کنید یا نشانی مستقیم MP3 را دستی وارد کنید. تصویر شاخص، کاور آهنگ خواهد بود.</p>
        <?php
    }

    public function save_track($post_id, $post) {
        if (!isset($_POST[self::NONCE_NAME]) ||
            !wp_verify_nonce(sanitize_text_field(wp_unslash($_POST[self::NONCE_NAME])), self::NONCE_ACTION)) {
            return;
        }
        if (defined('DOING_AUTOSAVE') && DOING_AUTOSAVE) {
            return;
        }
        if (!current_user_can('edit_post', $post_id)) {
            return;
        }

        $fields = array(
            '_avk_artist' => 'avk_artist',
            '_avk_album' => 'avk_album',
            '_avk_duration' => 'avk_duration',
        );
        foreach ($fields as $meta_key => $field) {
            $value = isset($_POST[$field]) ? sanitize_text_field(wp_unslash($_POST[$field])) : '';
            update_post_meta($post_id, $meta_key, $value);
        }

        $audio_url = isset($_POST['avk_audio_url']) ? esc_url_raw(wp_unslash($_POST['avk_audio_url']), array('http', 'https')) : '';
        update_post_meta($post_id, '_avk_audio_url', $audio_url);
        $lyrics = isset($_POST['avk_lyrics']) ? sanitize_textarea_field(wp_unslash($_POST['avk_lyrics'])) : '';
        update_post_meta($post_id, '_avk_lyrics', $lyrics);
        $crew_fields = array(
            '_avk_keyboard_player' => 'avk_keyboard_player',
            '_avk_percussion_player' => 'avk_percussion_player',
            '_avk_drums_player' => 'avk_drums_player',
            '_avk_sound_engineer' => 'avk_sound_engineer',
        );
        foreach ($crew_fields as $meta_key => $field) {
            $value = isset($_POST[$field]) ? sanitize_text_field(wp_unslash($_POST[$field])) : '';
            update_post_meta($post_id, $meta_key, $value);
        }
        $this->maybe_notify_new_track($post_id);
    }

    public function register_routes() {
        register_rest_route('avaye-kavir/v1', '/comments', array(
            array('methods' => WP_REST_Server::READABLE, 'callback' => array($this, 'get_track_comments'), 'permission_callback' => '__return_true'),
            array('methods' => 'POST', 'callback' => array($this, 'submit_track_comment'), 'permission_callback' => '__return_true'),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/comments', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'admin_list_comments'),
            'permission_callback' => array($this, 'admin_permission'),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/comments/(?P<id>\\d+)', array(
            'methods' => 'POST',
            'callback' => array($this, 'admin_update_comment'),
            'permission_callback' => array($this, 'admin_permission'),
        ));
        register_rest_route('avaye-kavir/v1', '/tracks/(?P<id>\\d+)/play', array(
            'methods' => 'POST',
            'callback' => array($this, 'record_play'),
            'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/app/install', array(
            'methods' => 'POST',
            'callback' => array($this, 'record_install'),
            'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/admin/statistics', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'admin_statistics'),
            'permission_callback' => array($this, 'admin_permission'),
        ));
        register_rest_route('avaye-kavir/v1', '/popular', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'get_popular'),
            'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/bookings', array(
            'methods' => 'POST',
            'callback' => array($this, 'create_booking'),
            'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/admin/me', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'admin_me'),
            'permission_callback' => array($this, 'admin_permission'),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/tracks', array(
            array('methods' => WP_REST_Server::READABLE, 'callback' => array($this, 'admin_list_tracks'), 'permission_callback' => array($this, 'admin_permission')),
            array('methods' => 'POST', 'callback' => array($this, 'admin_save_track'), 'permission_callback' => array($this, 'admin_permission')),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/tracks/(?P<id>\\d+)', array(
            array('methods' => 'POST, PUT, PATCH', 'callback' => array($this, 'admin_save_track'), 'permission_callback' => array($this, 'admin_permission')),
            array('methods' => 'DELETE', 'callback' => array($this, 'admin_delete_track'), 'permission_callback' => array($this, 'admin_permission')),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/videos', array(
            array('methods' => WP_REST_Server::READABLE, 'callback' => array($this, 'admin_list_videos'), 'permission_callback' => array($this, 'admin_permission')),
            array('methods' => 'POST', 'callback' => array($this, 'admin_save_video'), 'permission_callback' => array($this, 'admin_permission')),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/videos/(?P<id>\\d+)', array(
            array('methods' => 'POST, PUT, PATCH', 'callback' => array($this, 'admin_save_video'), 'permission_callback' => array($this, 'admin_permission')),
            array('methods' => 'DELETE', 'callback' => array($this, 'admin_delete_video'), 'permission_callback' => array($this, 'admin_permission')),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/bookings', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'admin_list_bookings'),
            'permission_callback' => array($this, 'admin_permission'),
        ));
        register_rest_route('avaye-kavir/v1', '/admin/bookings/(?P<id>\\d+)', array(
            'methods' => 'POST, PUT, PATCH',
            'callback' => array($this, 'admin_update_booking'),
            'permission_callback' => array($this, 'admin_permission'),
        ));
        register_rest_route('avaye-kavir/v1', '/videos', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'get_videos'),
            'permission_callback' => '__return_true',
        ));

        register_rest_route('avaye-kavir/v1', '/catalog', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'get_catalog'),
            'permission_callback' => '__return_true',
        ));

        register_rest_route('avaye-kavir/v1', '/home-config', array(
            'methods' => WP_REST_Server::READABLE,
            'callback' => array($this, 'get_home_config'),
            'permission_callback' => '__return_true',
        ));
        register_rest_route('avaye-kavir/v1', '/admin/home-config', array(
            array('methods' => WP_REST_Server::READABLE, 'callback' => array($this, 'admin_get_home_config'), 'permission_callback' => array($this, 'admin_permission')),
            array('methods' => 'POST', 'callback' => array($this, 'admin_save_home_config'), 'permission_callback' => array($this, 'admin_permission')),
        ));
    }


    /**
     * Register a separate video library in the WordPress admin.
     */
    public function register_video_post_type() {
        $labels = array(
            'name' => 'موزیک‌ویدئوها',
            'singular_name' => 'موزیک‌ویدئو',
            'add_new' => 'افزودن ویدئو',
            'add_new_item' => 'افزودن موزیک‌ویدئوی جدید',
            'edit_item' => 'ویرایش موزیک‌ویدئو',
            'new_item' => 'موزیک‌ویدئوی جدید',
            'search_items' => 'جستجوی ویدئوها',
            'not_found' => 'ویدئویی پیدا نشد',
            'menu_name' => 'موزیک‌ویدئوها',
        );

        register_post_type(self::VIDEO_POST_TYPE, array(
            'labels' => $labels,
            'public' => false,
            'show_ui' => true,
            'show_in_menu' => true,
            'menu_icon' => 'dashicons-video-alt3',
            'supports' => array('title', 'thumbnail'),
            'has_archive' => false,
            'show_in_rest' => false,
        ));
    }

    public function add_video_meta_boxes() {
        add_meta_box(
            'avk_video_details',
            'اطلاعات موزیک‌ویدئو',
            array($this, 'render_video_meta_box'),
            self::VIDEO_POST_TYPE,
            'normal',
            'high'
        );
    }

    public function render_video_meta_box($post) {
        wp_nonce_field('avk_save_video', 'avk_video_nonce');
        $description = get_post_meta($post->ID, '_avk_video_description', true);
        $duration = get_post_meta($post->ID, '_avk_video_duration', true);
        $video_url = get_post_meta($post->ID, '_avk_video_url', true);
        ?>
        <p><label for="avk_video_description">توضیحات ویدئو</label><br>
        <textarea class="widefat" rows="3" id="avk_video_description" name="avk_video_description"><?php echo esc_textarea($description); ?></textarea></p>
        <p><label for="avk_video_duration">مدت ویدئو (مثلاً ۴:۳۵)</label><br>
        <input class="widefat" id="avk_video_duration" name="avk_video_duration" type="text" value="<?php echo esc_attr($duration); ?>"></p>
        <p><label for="avk_video_url">آدرس مستقیم فایل ویدئو (MP4)</label><br>
        <input class="widefat" id="avk_video_url" name="avk_video_url" type="url" value="<?php echo esc_url($video_url); ?>" placeholder="https://example.com/video.mp4"></p>
        <p class="description">ویدئو را از بخش رسانه وردپرس بارگذاری کنید و نشانی مستقیم فایل را اینجا قرار دهید. تصویر شاخص، تصویر روی کارت ویدئو خواهد بود. برای سازگاری بیشتر از MP4 با کدک H.264 استفاده کنید.</p>
        <?php
    }

    public function save_video($post_id, $post) {
        if (!isset($_POST['avk_video_nonce']) ||
            !wp_verify_nonce(sanitize_text_field(wp_unslash($_POST['avk_video_nonce'])), 'avk_save_video')) {
            return;
        }
        if (defined('DOING_AUTOSAVE') && DOING_AUTOSAVE) {
            return;
        }
        if (!current_user_can('edit_post', $post_id)) {
            return;
        }

        $description = isset($_POST['avk_video_description'])
            ? sanitize_textarea_field(wp_unslash($_POST['avk_video_description']))
            : '';
        $duration = isset($_POST['avk_video_duration'])
            ? sanitize_text_field(wp_unslash($_POST['avk_video_duration']))
            : '';
        $video_url = isset($_POST['avk_video_url'])
            ? esc_url_raw(wp_unslash($_POST['avk_video_url']), array('http', 'https'))
            : '';

        update_post_meta($post_id, '_avk_video_description', $description);
        update_post_meta($post_id, '_avk_video_duration', $duration);
        update_post_meta($post_id, '_avk_video_url', $video_url);
    }

    public function get_videos($request) {
        $query = new WP_Query(array(
            'post_type' => self::VIDEO_POST_TYPE,
            'post_status' => 'publish',
            'posts_per_page' => 100,
            'orderby' => 'date',
            'order' => 'DESC',
            'no_found_rows' => true,
        ));

        $videos = array();
        foreach ($query->posts as $post) {
            $video_url = get_post_meta($post->ID, '_avk_video_url', true);
            if (!$video_url) {
                continue;
            }
            $videos[] = array(
                'id' => (string) $post->ID,
                'title' => get_the_title($post),
                'description' => (string) get_post_meta($post->ID, '_avk_video_description', true),
                'duration' => (string) get_post_meta($post->ID, '_avk_video_duration', true),
                'video_url' => esc_url_raw($video_url),
                'thumbnail_url' => get_the_post_thumbnail_url($post, 'large') ?: null,
            );
        }

        return rest_ensure_response(array('videos' => $videos));
    }


    public function register_booking_post_type() {
        register_post_type(self::BOOKING_POST_TYPE, array(
            'labels' => array('name' => 'درخواست‌های رزرو', 'singular_name' => 'درخواست رزرو', 'menu_name' => 'درخواست‌های رزرو'),
            'public' => false, 'show_ui' => true, 'show_in_menu' => true,
            'menu_icon' => 'dashicons-calendar-alt', 'supports' => array('title'),
            'has_archive' => false, 'show_in_rest' => false,
        ));
    }

    public function admin_permission() {
        return current_user_can('manage_options');
    }

    public function admin_me($request) {
        $user = wp_get_current_user();
        return rest_ensure_response(array(
            'id' => (int) $user->ID,
            'name' => $user->display_name,
            'username' => $user->user_login,
            'is_admin' => current_user_can('manage_options'),
        ));
    }

    private function admin_post_list($post_type) {
        $query = new WP_Query(array('post_type' => $post_type, 'post_status' => array('publish', 'draft', 'private'), 'posts_per_page' => 100, 'orderby' => 'date', 'order' => 'DESC'));
        $items = array();
        foreach ($query->posts as $post) {
            $item = array('id' => (int) $post->ID, 'title' => get_the_title($post), 'status' => $post->post_status, 'cover_url' => get_the_post_thumbnail_url($post, 'large') ?: null);
            if ($post_type === self::POST_TYPE) {
                $item += array('artist' => get_post_meta($post->ID, '_avk_artist', true), 'album' => get_post_meta($post->ID, '_avk_album', true), 'duration' => get_post_meta($post->ID, '_avk_duration', true), 'audio_url' => get_post_meta($post->ID, '_avk_audio_url', true), 'lyrics' => get_post_meta($post->ID, '_avk_lyrics', true), 'keyboard_player' => get_post_meta($post->ID, '_avk_keyboard_player', true), 'percussion_player' => get_post_meta($post->ID, '_avk_percussion_player', true), 'drums_player' => get_post_meta($post->ID, '_avk_drums_player', true), 'sound_engineer' => get_post_meta($post->ID, '_avk_sound_engineer', true), 'category_id' => (string) get_post_meta($post->ID, '_avk_category_id', true));
            } else {
                $item += array('description' => get_post_meta($post->ID, '_avk_video_description', true), 'duration' => get_post_meta($post->ID, '_avk_video_duration', true), 'video_url' => get_post_meta($post->ID, '_avk_video_url', true));
            }
            $items[] = $item;
        }
        return rest_ensure_response(array('items' => $items));
    }

    public function admin_list_tracks($request) { return $this->admin_post_list(self::POST_TYPE); }
    public function admin_list_videos($request) { return $this->admin_post_list(self::VIDEO_POST_TYPE); }

    public function admin_save_track($request) {
        $id = (int) $request->get_param('id');
        $title = sanitize_text_field((string) $request->get_param('title'));
        if ($title === '') return new WP_Error('avk_title_required', 'عنوان آهنگ الزامی است.', array('status' => 400));
        $post_data = array('post_type' => self::POST_TYPE, 'post_title' => $title, 'post_status' => $request->get_param('status') === 'draft' ? 'draft' : 'publish');
        if ($id) $post_data['ID'] = $id;
        $saved = $id ? wp_update_post($post_data, true) : wp_insert_post($post_data, true);
        if (is_wp_error($saved)) return $saved;
        update_post_meta($saved, '_avk_artist', sanitize_text_field((string) $request->get_param('artist')));
        update_post_meta($saved, '_avk_album', sanitize_text_field((string) $request->get_param('album')));
        update_post_meta($saved, '_avk_duration', sanitize_text_field((string) $request->get_param('duration')));
        update_post_meta($saved, '_avk_audio_url', esc_url_raw((string) $request->get_param('audio_url'), array('http', 'https')));
        update_post_meta($saved, '_avk_lyrics', sanitize_textarea_field((string) $request->get_param('lyrics')));
        update_post_meta($saved, '_avk_keyboard_player', sanitize_text_field((string) $request->get_param('keyboard_player')));
        update_post_meta($saved, '_avk_percussion_player', sanitize_text_field((string) $request->get_param('percussion_player')));
        update_post_meta($saved, '_avk_drums_player', sanitize_text_field((string) $request->get_param('drums_player')));
        update_post_meta($saved, '_avk_sound_engineer', sanitize_text_field((string) $request->get_param('sound_engineer')));
        update_post_meta($saved, '_avk_category_id', sanitize_text_field((string) $request->get_param('category_id')));
        $featured = absint($request->get_param('featured_media'));
        if ($featured) set_post_thumbnail($saved, $featured);
        $this->maybe_notify_new_track($saved);
        return rest_ensure_response(array('id' => (int) $saved, 'message' => 'آهنگ ذخیره شد.'));
    }

    public function admin_delete_track($request) {
        $deleted = wp_delete_post((int) $request['id'], true);
        if (!$deleted) return new WP_Error('avk_not_found', 'آهنگ پیدا نشد.', array('status' => 404));
        return rest_ensure_response(array('deleted' => true));
    }

    public function admin_save_video($request) {
        $id = (int) $request->get_param('id');
        $title = sanitize_text_field((string) $request->get_param('title'));
        if ($title === '') return new WP_Error('avk_title_required', 'عنوان ویدئو الزامی است.', array('status' => 400));
        $post_data = array('post_type' => self::VIDEO_POST_TYPE, 'post_title' => $title, 'post_status' => $request->get_param('status') === 'draft' ? 'draft' : 'publish');
        if ($id) $post_data['ID'] = $id;
        $saved = $id ? wp_update_post($post_data, true) : wp_insert_post($post_data, true);
        if (is_wp_error($saved)) return $saved;
        update_post_meta($saved, '_avk_video_description', sanitize_textarea_field((string) $request->get_param('description')));
        update_post_meta($saved, '_avk_video_duration', sanitize_text_field((string) $request->get_param('duration')));
        update_post_meta($saved, '_avk_video_url', esc_url_raw((string) $request->get_param('video_url'), array('http', 'https')));
        $featured = absint($request->get_param('featured_media'));
        if ($featured) set_post_thumbnail($saved, $featured);
        return rest_ensure_response(array('id' => (int) $saved, 'message' => 'ویدئو ذخیره شد.'));
    }

    public function admin_delete_video($request) {
        $deleted = wp_delete_post((int) $request['id'], true);
        if (!$deleted) return new WP_Error('avk_not_found', 'ویدئو پیدا نشد.', array('status' => 404));
        return rest_ensure_response(array('deleted' => true));
    }

    public function create_booking($request) {
        $name = sanitize_text_field((string) $request->get_param('name'));
        $phone = sanitize_text_field((string) $request->get_param('phone'));
        $date = sanitize_text_field((string) $request->get_param('date'));
        if ($name === '' || $phone === '' || $date === '') return new WP_Error('avk_booking_required', 'نام، شماره تماس و تاریخ مراسم الزامی است.', array('status' => 400));
        $id = wp_insert_post(array('post_type' => self::BOOKING_POST_TYPE, 'post_status' => 'private', 'post_title' => $name . ' - ' . $date), true);
        if (is_wp_error($id)) return $id;
        update_post_meta($id, '_avk_booking_name', $name);
        update_post_meta($id, '_avk_booking_phone', $phone);
        update_post_meta($id, '_avk_booking_date', $date);
        update_post_meta($id, '_avk_booking_city', sanitize_text_field((string) $request->get_param('city')));
        update_post_meta($id, '_avk_booking_type', sanitize_text_field((string) $request->get_param('event_type')));
        update_post_meta($id, '_avk_booking_notes', sanitize_textarea_field((string) $request->get_param('notes')));
        update_post_meta($id, '_avk_booking_status', 'pending');
        return new WP_REST_Response(array('id' => (int) $id, 'status' => 'pending', 'message' => 'درخواست رزرو ثبت شد.'), 201);
    }

    public function admin_list_bookings($request) {
        $query = new WP_Query(array('post_type' => self::BOOKING_POST_TYPE, 'post_status' => array('private', 'publish'), 'posts_per_page' => 100, 'orderby' => 'date', 'order' => 'DESC'));
        $items = array();
        foreach ($query->posts as $post) {
            $items[] = array(
                'id' => (int) $post->ID,
                'name' => get_post_meta($post->ID, '_avk_booking_name', true),
                'phone' => get_post_meta($post->ID, '_avk_booking_phone', true),
                'date' => get_post_meta($post->ID, '_avk_booking_date', true),
                'city' => get_post_meta($post->ID, '_avk_booking_city', true),
                'event_type' => get_post_meta($post->ID, '_avk_booking_type', true),
                'notes' => get_post_meta($post->ID, '_avk_booking_notes', true),
                'status' => get_post_meta($post->ID, '_avk_booking_status', true) ?: 'pending',
            );
        }
        return rest_ensure_response(array('items' => $items));
    }

    public function admin_update_booking($request) {
        $id = absint($request['id']);
        if (get_post_type($id) !== self::BOOKING_POST_TYPE) return new WP_Error('avk_not_found', 'درخواست رزرو پیدا نشد.', array('status' => 404));
        $status = sanitize_key((string) $request->get_param('status'));
        if (!in_array($status, array('pending', 'confirmed', 'rejected'), true)) return new WP_Error('avk_invalid_status', 'وضعیت درخواست معتبر نیست.', array('status' => 400));
        update_post_meta($id, '_avk_booking_status', $status);
        return rest_ensure_response(array('id' => $id, 'status' => $status));
    }

    private function home_config_data() {
        $config = get_option('avk_home_config', array());
        if (!is_array($config)) $config = array();
        $categories = isset($config['categories']) && is_array($config['categories']) ? $config['categories'] : array();
        $has_explicit_banners = array_key_exists('banners', $config) && is_array($config['banners']);
        $banners = $has_explicit_banners ? $config['banners'] : array();
        $banners = array_values(array_filter(array_map(function($item) {
            if (!is_array($item)) return null;
            $image_url = esc_url_raw((string) ($item['image_url'] ?? ''), array('http', 'https'));
            if ($image_url === '') return null;
            return array(
                'id' => sanitize_text_field((string) ($item['id'] ?? wp_generate_uuid4())),
                'image_url' => $image_url,
                'link_url' => esc_url_raw((string) ($item['link_url'] ?? ''), array('http', 'https')),
                'interval_seconds' => max(2, min(60, absint($item['interval_seconds'] ?? 5))),
            );
        }, $banners), function($item) { return is_array($item); }));
        if (!$has_explicit_banners && empty($banners) && !empty($config['banner_image'])) {
            $banners[] = array(
                'id' => 'legacy-banner',
                'image_url' => esc_url_raw($config['banner_image']),
                'link_url' => '',
                'interval_seconds' => 5,
            );
        }
        return array(
            'banner_title' => isset($config['banner_title']) ? (string) $config['banner_title'] : 'آوای کویر',
            'banner_subtitle' => isset($config['banner_subtitle']) ? (string) $config['banner_subtitle'] : 'موسیقی برای لحظه‌های ماندگار',
            'banner_image' => isset($config['banner_image']) ? esc_url_raw($config['banner_image']) : '',
            'banners' => $banners,
            'categories' => array_values(array_filter(array_map(function($item) {
                if (!is_array($item)) return null;
                return array(
                    'id' => sanitize_text_field((string) ($item['id'] ?? '')),
                    'name' => sanitize_text_field((string) ($item['name'] ?? '')),
                    'image_url' => esc_url_raw((string) ($item['image_url'] ?? '')),
                );
            }, $categories), function($item) { return is_array($item) && $item['id'] !== '' && $item['name'] !== ''; })),
        );
    }

    public function get_home_config($request) {
        return rest_ensure_response($this->home_config_data());
    }

    public function admin_get_home_config($request) {
        return rest_ensure_response($this->home_config_data());
    }

    public function admin_save_home_config($request) {
        $categories = $request->get_param('categories');
        if (!is_array($categories)) {
            return new WP_Error('avk_categories_invalid', 'فهرست دسته‌بندی‌ها معتبر نیست.', array('status' => 400));
        }
        $existing = get_option('avk_home_config', array());
        if (!is_array($existing)) $existing = array();
        $config = array_merge($existing, array(
            'banner_title' => sanitize_text_field((string) $request->get_param('banner_title')),
            'banner_subtitle' => sanitize_text_field((string) $request->get_param('banner_subtitle')),
            'banner_image' => esc_url_raw((string) $request->get_param('banner_image'), array('http', 'https')),
            'categories' => array(),
        ));
        $banners = $request->get_param('banners');
        if (is_array($banners)) {
            $config['banners'] = array();
            foreach ($banners as $item) {
                if (!is_array($item)) continue;
                $image_url = esc_url_raw((string) ($item['image_url'] ?? ''), array('http', 'https'));
                if ($image_url === '') continue;
                $config['banners'][] = array(
                    'id' => sanitize_text_field((string) ($item['id'] ?? wp_generate_uuid4())),
                    'image_url' => $image_url,
                    'link_url' => esc_url_raw((string) ($item['link_url'] ?? ''), array('http', 'https')),
                    'interval_seconds' => max(2, min(60, absint($item['interval_seconds'] ?? 5))),
                );
            }
            // Keep the legacy single-banner field synchronized, including clearing it when all banners are deleted.
            $config['banner_image'] = !empty($config['banners']) ? $config['banners'][0]['image_url'] : '';
        }
        foreach ($categories as $item) {
            if (!is_array($item)) continue;
            $name = sanitize_text_field((string) ($item['name'] ?? ''));
            if ($name === '') continue;
            $config['categories'][] = array(
                'id' => sanitize_text_field((string) ($item['id'] ?? wp_generate_uuid4())),
                'name' => $name,
                'image_url' => esc_url_raw((string) ($item['image_url'] ?? ''), array('http', 'https')),
            );
        }
        update_option('avk_home_config', $config, false);
        return rest_ensure_response(array('saved' => true, 'config' => $this->home_config_data()));
    }

    private function ensure_install_table() {
        global $wpdb;
        $table = $wpdb->prefix . 'avk_app_installs';
        if (get_option('avk_install_table_ready') === '1') return $table;
        require_once ABSPATH . 'wp-admin/includes/upgrade.php';
        $charset = $wpdb->get_charset_collate();
        $sql = "CREATE TABLE {$table} (
            id bigint(20) unsigned NOT NULL AUTO_INCREMENT,
            install_hash char(64) NOT NULL,
            installed_at datetime NOT NULL,
            PRIMARY KEY  (id),
            UNIQUE KEY install_hash (install_hash)
        ) {$charset};";
        dbDelta($sql);
        if ($wpdb->get_var($wpdb->prepare("SHOW TABLES LIKE %s", $table)) === $table) {
            update_option('avk_install_table_ready', '1', false);
        }
        return $table;
    }

    public function record_install($request) {
        global $wpdb;
        $install_id = strtolower(sanitize_text_field((string) $request->get_param('install_id')));
        if (!preg_match('/^[a-f0-9]{32}$/', $install_id)) {
            return new WP_Error('avk_invalid_install_id', 'شناسه نصب معتبر نیست.', array('status' => 400));
        }
        $table = $this->ensure_install_table();
        $wpdb->query($wpdb->prepare(
            "INSERT IGNORE INTO {$table} (install_hash, installed_at) VALUES (%s, %s)",
            hash('sha256', $install_id),
            current_time('mysql', true)
        ));
        if ($wpdb->last_error) {
            return new WP_Error('avk_install_record_failed', 'ثبت نصب برنامه انجام نشد.', array('status' => 500));
        }
        return rest_ensure_response(array('registered' => true));
    }

    public function admin_statistics($request) {
        global $wpdb;
        $table = $this->ensure_install_table();
        $installs = (int) $wpdb->get_var("SELECT COUNT(*) FROM {$table}");
        $query = new WP_Query(array(
            'post_type' => self::POST_TYPE,
            'post_status' => 'publish',
            'posts_per_page' => -1,
            'orderby' => 'date',
            'order' => 'DESC',
            'no_found_rows' => true,
        ));
        $tracks = array();
        $total_plays = 0;
        foreach ($query->posts as $post) {
            $audio_url = get_post_meta($post->ID, '_avk_audio_url', true);
            if (!$audio_url) continue;
            $plays = (int) get_post_meta($post->ID, '_avk_play_count', true);
            $total_plays += $plays;
            $tracks[] = array(
                'id' => (int) $post->ID,
                'title' => get_the_title($post),
                'artist' => (string) get_post_meta($post->ID, '_avk_artist', true),
                'play_count' => $plays,
            );
        }
        usort($tracks, function($a, $b) { return $b['play_count'] <=> $a['play_count']; });
        return rest_ensure_response(array(
            'total_installs' => $installs,
            'total_plays' => $total_plays,
            'tracks' => $tracks,
        ));
    }

    public function record_play($request) {
        $id = absint($request['id']);
        if (get_post_type($id) !== self::POST_TYPE || get_post_status($id) !== 'publish') return new WP_Error('avk_not_found', 'آهنگ پیدا نشد.', array('status' => 404));
        $count = (int) get_post_meta($id, '_avk_play_count', true);
        update_post_meta($id, '_avk_play_count', $count + 1);
        return rest_ensure_response(array('id' => $id, 'play_count' => $count + 1));
    }

    public function get_popular($request) {
        $query = new WP_Query(array(
            'post_type' => self::POST_TYPE, 'post_status' => 'publish', 'posts_per_page' => 20,
            'meta_key' => '_avk_play_count', 'orderby' => 'meta_value_num', 'order' => 'DESC', 'no_found_rows' => true,
        ));
        $tracks = array();
        foreach ($query->posts as $post) {
            $audio_url = get_post_meta($post->ID, '_avk_audio_url', true);
            if (!$audio_url) continue;
            $tracks[] = array(
                'id' => (string) $post->ID, 'title' => get_the_title($post),
                'artist' => (string) get_post_meta($post->ID, '_avk_artist', true),
                'album' => (string) get_post_meta($post->ID, '_avk_album', true),
                'duration' => (string) get_post_meta($post->ID, '_avk_duration', true),
                'audio_url' => esc_url_raw($audio_url),
                'cover_url' => get_the_post_thumbnail_url($post, 'large') ?: null,
                'play_count' => (int) get_post_meta($post->ID, '_avk_play_count', true),
                'lyrics' => (string) get_post_meta($post->ID, '_avk_lyrics', true),
                'keyboard_player' => (string) get_post_meta($post->ID, '_avk_keyboard_player', true),
                'percussion_player' => (string) get_post_meta($post->ID, '_avk_percussion_player', true),
                'drums_player' => (string) get_post_meta($post->ID, '_avk_drums_player', true),
                'sound_engineer' => (string) get_post_meta($post->ID, '_avk_sound_engineer', true),
                'category_id' => (string) get_post_meta($post->ID, '_avk_category_id', true),
            );
        }
        return rest_ensure_response(array('tracks' => $tracks));
    }

    /**
     * Add the published music library to the site's main page.
     */
    public function append_home_music_catalog($content) {
        if (is_admin() || !is_front_page() || !is_main_query() || !in_the_loop()) {
            return $content;
        }
        if (strpos($content, 'avk-home-music-catalog') !== false) {
            return $content;
        }
        $query = new WP_Query(array(
            'post_type' => self::POST_TYPE,
            'post_status' => 'publish',
            'posts_per_page' => 100,
            'orderby' => 'date',
            'order' => 'DESC',
            'no_found_rows' => true,
        ));
        if (!$query->have_posts()) {
            return $content;
        }
        ob_start();
        ?>
        <section id="avk-home-music-catalog" dir="rtl" style="margin:36px auto;padding:24px 16px;max-width:1100px;background:#111;border:1px solid #8b6a2b;border-radius:16px;color:#f5e7c2">
            <h2 style="margin:0 0 20px;color:#d7b56d;text-align:center">آهنگ‌های آوای کویر</h2>
            <div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:16px">
            <?php while ($query->have_posts()) : $query->the_post();
                $track_id = get_the_ID();
                $audio_url = get_post_meta($track_id, '_avk_audio_url', true);
                if (!$audio_url) continue;
                $artist = get_post_meta($track_id, '_avk_artist', true);
                $crew = array(
                    'نوازنده کیبورد' => get_post_meta($track_id, '_avk_keyboard_player', true),
                    'نوازنده پرکاشن' => get_post_meta($track_id, '_avk_percussion_player', true),
                    'نوازنده ضرب و تمپو' => get_post_meta($track_id, '_avk_drums_player', true),
                    'صدابردار و تنظیم صدا' => get_post_meta($track_id, '_avk_sound_engineer', true),
                );
                ?>
                <article style="padding:16px;background:#1b1b1b;border:1px solid #5b4725;border-radius:12px">
                    <?php if (has_post_thumbnail($track_id)) : ?>
                        <div style="margin-bottom:12px"><?php echo get_the_post_thumbnail($track_id, 'medium', array('style' => 'width:100%;height:auto;border-radius:9px;display:block')); ?></div>
                    <?php endif; ?>
                    <h3 style="margin:0 0 6px;color:#f3d48b;font-size:18px"><?php echo esc_html(get_the_title()); ?></h3>
                    <?php if ($artist) : ?><p style="margin:0 0 12px;color:#c9c0ad"><?php echo esc_html($artist); ?></p><?php endif; ?>
                    <audio controls preload="none" style="width:100%;margin:4px 0 10px"><source src="<?php echo esc_url($audio_url); ?>" type="audio/mpeg">مرورگر شما از پخش صوت پشتیبانی نمی‌کند.</audio>
                    <?php $has_crew = false; foreach ($crew as $crew_name => $crew_value) { if ($crew_value !== '') { $has_crew = true; break; } } ?>
                    <?php if ($has_crew) : ?>
                        <details style="margin-top:8px;color:#e8d8b5">
                            <summary style="cursor:pointer;color:#d7b56d">عوامل و نوازندگان</summary>
                            <ul style="padding-right:20px;margin:10px 0 0">
                                <?php foreach ($crew as $crew_name => $crew_value) : if ($crew_value !== '') : ?>
                                    <li style="margin:5px 0"><?php echo esc_html($crew_name . ': ' . $crew_value); ?></li>
                                <?php endif; endforeach; ?>
                            </ul>
                        </details>
                    <?php endif; ?>
                </article>
            <?php endwhile; ?>
            </div>
        </section>
        <?php
        wp_reset_postdata();
        return $content . ob_get_clean();
    }

    public function get_catalog($request) {
        $query = new WP_Query(array(
            'post_type' => self::POST_TYPE,
            'post_status' => 'publish',
            'posts_per_page' => 100,
            'orderby' => 'date',
            'order' => 'DESC',
            'no_found_rows' => true,
        ));

        $tracks = array();
        foreach ($query->posts as $post) {
            $audio_url = get_post_meta($post->ID, '_avk_audio_url', true);
            if (!$audio_url) {
                continue;
            }
            $tracks[] = array(
                'id' => (string) $post->ID,
                'title' => get_the_title($post),
                'artist' => (string) get_post_meta($post->ID, '_avk_artist', true),
                'album' => (string) get_post_meta($post->ID, '_avk_album', true),
                'duration' => (string) get_post_meta($post->ID, '_avk_duration', true),
                'audio_url' => esc_url_raw($audio_url),
                'cover_url' => get_the_post_thumbnail_url($post, 'large') ?: null,
                'play_count' => (int) get_post_meta($post->ID, '_avk_play_count', true),
                'lyrics' => (string) get_post_meta($post->ID, '_avk_lyrics', true),
                'keyboard_player' => (string) get_post_meta($post->ID, '_avk_keyboard_player', true),
                'percussion_player' => (string) get_post_meta($post->ID, '_avk_percussion_player', true),
                'drums_player' => (string) get_post_meta($post->ID, '_avk_drums_player', true),
                'sound_engineer' => (string) get_post_meta($post->ID, '_avk_sound_engineer', true),
                'category_id' => (string) get_post_meta($post->ID, '_avk_category_id', true),
            );
        }

        return rest_ensure_response(array('tracks' => $tracks));
    }
    /**
     * Comments are stored as pending WordPress posts. Only administrators can publish them.
     */
    public function register_comment_post_type() {
        register_post_type('avk_comment', array(
            'labels' => array(
                'name' => 'نظرات آهنگ‌ها',
                'singular_name' => 'نظر آهنگ',
                'menu_name' => 'نظرات آهنگ‌ها',
                'edit_item' => 'بررسی نظر',
            ),
            'public' => false,
            'show_ui' => true,
            'show_in_menu' => true,
            'show_in_rest' => false,
            'supports' => array('title', 'editor'),
            'capability_type' => 'post',
            'map_meta_cap' => true,
        ));
    }

    private function verify_firebase_comment_user($request) {
        $authorization = (string) $request->get_header('authorization');
        if (!preg_match('/^Bearer\\s+(.+)$/i', $authorization, $matches)) {
            return new WP_Error('avk_comment_auth', 'برای ثبت نظر ابتدا وارد حساب کاربری شوید.', array('status' => 401));
        }
        $id_token = trim($matches[1]);
        if ($id_token === '' || strlen($id_token) > 5000) {
            return new WP_Error('avk_comment_auth', 'نشست کاربری معتبر نیست.', array('status' => 401));
        }
        $response = wp_remote_post(
            'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=AIzaSyCS6aRJyCjHNHbiESUPsA_fm_ZcwYWLbB8',
            array(
                'timeout' => 15,
                'headers' => array('Content-Type' => 'application/json'),
                'body' => wp_json_encode(array('idToken' => $id_token)),
            )
        );
        if (is_wp_error($response) || wp_remote_retrieve_response_code($response) !== 200) {
            return new WP_Error('avk_comment_auth', 'ورود شما منقضی شده است؛ دوباره وارد حساب شوید.', array('status' => 401));
        }
        $body = json_decode(wp_remote_retrieve_body($response), true);
        $user = is_array($body) && !empty($body['users'][0]) ? $body['users'][0] : null;
        if (!$user || empty($user['localId'])) {
            return new WP_Error('avk_comment_auth', 'حساب کاربری تأیید نشد.', array('status' => 401));
        }
        return array(
            'uid' => sanitize_text_field((string) $user['localId']),
            'name' => sanitize_text_field((string) ($user['displayName'] ?? 'کاربر آوای کویر')),
        );
    }

    public function submit_track_comment($request) {
        $user = $this->verify_firebase_comment_user($request);
        if (is_wp_error($user)) return $user;

        $track_id = absint($request->get_param('track_id'));
        $comment = trim((string) $request->get_param('comment'));
        if (!$track_id || get_post_type($track_id) !== self::POST_TYPE || get_post_status($track_id) !== 'publish') {
            return new WP_Error('avk_comment_track', 'آهنگ موردنظر پیدا نشد.', array('status' => 404));
        }
        if ($comment === '' || mb_strlen($comment, 'UTF-8') > 1000) {
            return new WP_Error('avk_comment_length', 'متن نظر باید بین ۱ تا ۱۰۰۰ نویسه باشد.', array('status' => 400));
        }

        $rate_key = 'avk_comment_rate_' . md5($user['uid']);
        if (get_transient($rate_key)) {
            return new WP_Error('avk_comment_rate', 'لطفاً کمی صبر کنید و دوباره نظر بفرستید.', array('status' => 429));
        }
        set_transient($rate_key, 1, 8);

        $comment_id = wp_insert_post(array(
            'post_type' => 'avk_comment',
            'post_status' => 'pending',
            'post_title' => 'نظر برای ' . get_the_title($track_id),
            'post_content' => sanitize_textarea_field($comment),
        ), true);
        if (is_wp_error($comment_id)) return $comment_id;

        update_post_meta($comment_id, '_avk_comment_track_id', $track_id);
        update_post_meta($comment_id, '_avk_comment_uid', $user['uid']);
        update_post_meta($comment_id, '_avk_comment_author', $user['name'] ?: 'کاربر آوای کویر');

        return rest_ensure_response(array(
            'success' => true,
            'status' => 'pending',
            'message' => 'نظر شما ثبت شد و پس از تأیید مدیر نمایش داده می‌شود.',
        ));
    }

    public function get_track_comments($request) {
        $track_id = absint($request->get_param('track_id'));
        if (!$track_id || get_post_type($track_id) !== self::POST_TYPE) {
            return new WP_Error('avk_comment_track', 'آهنگ موردنظر پیدا نشد.', array('status' => 404));
        }
        $query = new WP_Query(array(
            'post_type' => 'avk_comment',
            'post_status' => 'publish',
            'posts_per_page' => 100,
            'orderby' => 'date',
            'order' => 'ASC',
            'meta_query' => array(array('key' => '_avk_comment_track_id', 'value' => $track_id, 'compare' => '=')),
            'no_found_rows' => true,
        ));
        $comments = array();
        foreach ($query->posts as $post) {
            $comments[] = array(
                'id' => (int) $post->ID,
                'name' => (string) get_post_meta($post->ID, '_avk_comment_author', true),
                'comment' => (string) $post->post_content,
                'date' => get_post_time('c', true, $post),
            );
        }
        return rest_ensure_response(array('comments' => $comments));
    }

    public function admin_list_comments($request) {
        $query = new WP_Query(array(
            'post_type' => 'avk_comment',
            'post_status' => array('pending', 'publish'),
            'posts_per_page' => 100,
            'orderby' => 'date',
            'order' => 'DESC',
            'no_found_rows' => true,
        ));
        $items = array();
        foreach ($query->posts as $post) {
            $track_id = (int) get_post_meta($post->ID, '_avk_comment_track_id', true);
            $items[] = array(
                'id' => (int) $post->ID,
                'track_id' => $track_id,
                'track_title' => get_the_title($track_id),
                'name' => (string) get_post_meta($post->ID, '_avk_comment_author', true),
                'comment' => (string) $post->post_content,
                'status' => $post->post_status,
                'date' => get_post_time('c', true, $post),
            );
        }
        return rest_ensure_response(array('items' => $items));
    }

    public function admin_update_comment($request) {
        $comment_id = absint($request['id']);
        $post = get_post($comment_id);
        if (!$post || $post->post_type !== 'avk_comment') {
            return new WP_Error('avk_comment_not_found', 'نظر پیدا نشد.', array('status' => 404));
        }
        $action = sanitize_key((string) $request->get_param('action'));
        if ($action === 'approve') {
            wp_update_post(array('ID' => $comment_id, 'post_status' => 'publish'));
            return rest_ensure_response(array('success' => true, 'status' => 'publish'));
        }
        if ($action === 'delete') {
            wp_delete_post($comment_id, true);
            return rest_ensure_response(array('success' => true, 'deleted' => true));
        }
        return new WP_Error('avk_comment_action', 'عملیات نامعتبر است.', array('status' => 400));
    }

}

new Avaye_Kavir_Music_Library();
