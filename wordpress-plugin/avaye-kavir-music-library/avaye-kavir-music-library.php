<?php
/**
 * Plugin Name: Avaye Kavir Music Library
 * Description: Song and music-video libraries with read-only APIs for the Avaye Kavir Android app.
 * Version: 1.1.0
 * Author: Avaye Kavir
 * Text Domain: avaye-kavir
 */

if (!defined('ABSPATH')) {
    exit;
}

final class Avaye_Kavir_Music_Library {
    const POST_TYPE = 'avk_track';
    const VIDEO_POST_TYPE = 'avk_video';
    const NONCE_ACTION = 'avk_save_track';
    const NONCE_NAME = 'avk_track_nonce';

    public function __construct() {
        add_action('init', array($this, 'register_post_type'));
        add_action('init', array($this, 'register_video_post_type'));
        add_action('add_meta_boxes', array($this, 'add_meta_boxes'));
        add_action('save_post_' . self::POST_TYPE, array($this, 'save_track'), 10, 2);
        add_action('add_meta_boxes', array($this, 'add_video_meta_boxes'));
        add_action('save_post_' . self::VIDEO_POST_TYPE, array($this, 'save_video'), 10, 2);
        add_action('rest_api_init', array($this, 'register_routes'));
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
        ?>
        <p><label for="avk_artist">نام خواننده</label><br>
        <input class="widefat" id="avk_artist" name="avk_artist" type="text" value="<?php echo esc_attr($artist); ?>"></p>
        <p><label for="avk_album">نام آلبوم</label><br>
        <input class="widefat" id="avk_album" name="avk_album" type="text" value="<?php echo esc_attr($album); ?>"></p>
        <p><label for="avk_duration">مدت آهنگ (مثلاً ۴:۲۸)</label><br>
        <input class="widefat" id="avk_duration" name="avk_duration" type="text" value="<?php echo esc_attr($duration); ?>"></p>
        <p><label for="avk_audio_url">آدرس مستقیم فایل MP3</label><br>
        <input class="widefat" id="avk_audio_url" name="avk_audio_url" type="url" value="<?php echo esc_url($audio_url); ?>" placeholder="https://example.com/song.mp3"></p>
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
    }

    public function register_routes() {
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
            );
        }

        return rest_ensure_response(array('tracks' => $tracks));
    }
}

new Avaye_Kavir_Music_Library();

require_once __DIR__ . '/mobile-api.php';
