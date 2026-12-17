<?php
/**
 * Plugin Name: Avaye Kavir Music Library
 * Description: Music, video, booking and manager APIs for the Avaye Kavir Android app.
 * Version: 1.3.0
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
        add_action('init', array($this, 'register_video_post_type'));
        add_action('init', array($this, 'register_booking_post_type'));
        add_action('add_meta_boxes', array($this, 'add_meta_boxes'));
        add_action('save_post_' . self::POST_TYPE, array($this, 'save_track'), 10, 2);
        add_action('add_meta_boxes', array($this, 'add_video_meta_boxes'));
        add_action('save_post_' . self::VIDEO_POST_TYPE, array($this, 'save_video'), 10, 2);
        add_action('rest_api_init', array($this, 'register_routes'));
        add_action('transition_post_status', array($this, 'notify_new_track'), 10, 3);
    }

    /**
     * Send a Firebase Cloud Messaging notification when a track is first published.
     * The service-account JSON must live outside the public web root. Define
     * AVK_FIREBASE_SERVICE_ACCOUNT_PATH in wp-config.php with its absolute path.
     */
    public function notify_new_track($new_status, $old_status, $post) {
        if ($new_status !== 'publish' || $old_status === 'publish' || !($post instanceof WP_Post)) {
            return;
        }
        if ($post->post_type !== self::POST_TYPE) {
            return;
        }
        $audio_url = get_post_meta($post->ID, '_avk_audio_url', true);
        if (!$audio_url) {
            return;
        }
        $this->send_new_release_notification($post);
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
            return;
        }
        $service_account = json_decode(file_get_contents(AVK_FIREBASE_SERVICE_ACCOUNT_PATH), true);
        if (!is_array($service_account) || empty($service_account['project_id'])) {
            return;
        }
        $token = $this->avk_firebase_access_token($service_account);
        if (is_wp_error($token)) {
            error_log('Avaye Kavir FCM: ' . $token->get_error_message());
            return;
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
        if (is_wp_error($response) || wp_remote_retrieve_response_code($response) < 200 || wp_remote_retrieve_response_code($response) >= 300) {
            error_log('Avaye Kavir FCM: notification delivery failed.');
        }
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

    public function render_meta_box($post) {
        wp_nonce_field(self::NONCE_ACTION, self::NONCE_NAME);
        $artist = get_post_meta($post->ID, '_avk_artist', true);
        $album = get_post_meta($post->ID, '_avk_album', true);
        $duration = get_post_meta($post->ID, '_avk_duration', true);
        $audio_url = get_post_meta($post->ID, '_avk_audio_url', true);
        $lyrics = get_post_meta($post->ID, '_avk_lyrics', true);
        ?>
        <p><label for="avk_artist">نام خواننده</label><br>
        <input class="widefat" id="avk_artist" name="avk_artist" type="text" value="<?php echo esc_attr($artist); ?>"></p>
        <p><label for="avk_album">نام آلبوم</label><br>
        <input class="widefat" id="avk_album" name="avk_album" type="text" value="<?php echo esc_attr($album); ?>"></p>
        <p><label for="avk_duration">مدت آهنگ (مثلاً ۴:۲۸)</label><br>
        <input class="widefat" id="avk_duration" name="avk_duration" type="text" value="<?php echo esc_attr($duration); ?>"></p>
        <p><label for="avk_audio_url">آدرس مستقیم فایل MP3</label><br>
        <input class="widefat" id="avk_audio_url" name="avk_audio_url" type="url" value="<?php echo esc_url($audio_url); ?>" placeholder="https://example.com/song.mp3"></p>
        <p><label for="avk_lyrics">متن ترانه</label><br><textarea class="widefat" rows="8" id="avk_lyrics" name="avk_lyrics"><?php echo esc_textarea($lyrics); ?></textarea></p>
        <p class="description">ابتدا فایل آهنگ را از بخش رسانه وردپرس بارگذاری کنید و سپس نشانی فایل را اینجا قرار دهید. تصویر شاخص، کاور آهنگ خواهد بود.</p>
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

        $audio_url = isset($_POST['avk_audio_url']) ? esc_url_raw(wp_unslash($_POST['avk_audio_url'])) : '';
        update_post_meta($post_id, '_avk_audio_url', $audio_url);
        $lyrics = isset($_POST['avk_lyrics']) ? sanitize_textarea_field(wp_unslash($_POST['avk_lyrics'])) : '';
        update_post_meta($post_id, '_avk_lyrics', $lyrics);
    }

    public function register_routes() {
        register_rest_route('avaye-kavir/v1', '/tracks/(?P<id>\\d+)/play', array(
            'methods' => 'POST',
            'callback' => array($this, 'record_play'),
            'permission_callback' => '__return_true',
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
                $item += array('artist' => get_post_meta($post->ID, '_avk_artist', true), 'album' => get_post_meta($post->ID, '_avk_album', true), 'duration' => get_post_meta($post->ID, '_avk_duration', true), 'audio_url' => get_post_meta($post->ID, '_avk_audio_url', true), 'lyrics' => get_post_meta($post->ID, '_avk_lyrics', true), 'category_id' => (string) get_post_meta($post->ID, '_avk_category_id', true));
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
        update_post_meta($saved, '_avk_category_id', sanitize_text_field((string) $request->get_param('category_id')));
        $featured = absint($request->get_param('featured_media'));
        if ($featured) set_post_thumbnail($saved, $featured);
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
                'category_id' => (string) get_post_meta($post->ID, '_avk_category_id', true),
            );
        }
        return rest_ensure_response(array('tracks' => $tracks));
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
                'category_id' => (string) get_post_meta($post->ID, '_avk_category_id', true),
            );
        }

        return rest_ensure_response(array('tracks' => $tracks));
    }
}

new Avaye_Kavir_Music_Library();
