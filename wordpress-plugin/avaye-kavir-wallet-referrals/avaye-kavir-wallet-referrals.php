<?php
/**
 * Plugin Name: Avaye Kavir Wallet & Referrals
 * Description: Server-side wallet, lifetime referral rewards and manual withdrawals for Avaye Kavir.
 * Version: 1.0.9
 * Author: Avaye Kavir
 */
if (!defined('ABSPATH')) exit;

final class AVK_Wallet_Referrals {
    const NS='avaye-kavir/v1'; const REWARD=30000; const MAX_REFERRALS=3; const MIN_WITHDRAWAL=30000;
    private function reward_amount(){return max(0,(int)get_option('avk_wallet_reward_per_referral',self::REWARD));}
    private function referral_limit(){return max(0,(int)get_option('avk_wallet_max_referrals',self::MAX_REFERRALS));}
    private static $instance; private $wallets; private $ledger; private $withdrawals; private $referrals;
    public static function boot(){if(!self::$instance)self::$instance=new self();return self::$instance;}
    private function __construct(){
        global $wpdb; $this->wallets=$wpdb->prefix.'avk_wallets'; $this->ledger=$wpdb->prefix.'avk_wallet_ledger';
        $this->withdrawals=$wpdb->prefix.'avk_withdrawals'; $this->referrals=$wpdb->prefix.'avk_referrals';
        add_action('init',array($this,'maybe_install'),1); add_action('rest_api_init',array($this,'routes')); add_action('admin_menu',array($this,'admin_menu')); add_action('template_redirect',array($this,'invite_landing'));
    }
    public function maybe_install(){
        if(get_option('avk_wallet_schema_version')!=='1.0.9'){
            self::activate();
            global $wpdb;
            // Repair every column used by ledger INSERT/SELECT statements.
            $required_columns=array(
            'reference_key'=>"varchar(100) NOT NULL DEFAULT ''",
                'uid'=>"varchar(80) NOT NULL DEFAULT ''",
                'type'=>"varchar(30) NOT NULL DEFAULT ''",
                'amount'=>"bigint NOT NULL DEFAULT 0",
                'description'=>"varchar(255) NOT NULL DEFAULT ''",
                'related_uid'=>"varchar(80) NULL",
                'created_at'=>"datetime NULL"
            );
            $withdrawal_note=$wpdb->get_var($wpdb->prepare("SHOW COLUMNS FROM `{$this->withdrawals}` LIKE %s",'admin_note'));
            if(!$withdrawal_note)$wpdb->query("ALTER TABLE `{$this->withdrawals}` ADD COLUMN `admin_note` text NULL");
            $missing=array();
            foreach($required_columns as $name=>$definition){
                $column=$wpdb->get_var($wpdb->prepare("SHOW COLUMNS FROM `{$this->ledger}` LIKE %s",$name));
                if(!$column){
                    $wpdb->query("ALTER TABLE `{$this->ledger}` ADD COLUMN `{$name}` {$definition}");
                    $column=$wpdb->get_var($wpdb->prepare("SHOW COLUMNS FROM `{$this->ledger}` LIKE %s",$name));
                }
                if(!$column)$missing[]=$name;
            }
            $tables=array($this->wallets,$this->ledger,$this->withdrawals,$this->referrals);
            $all_innodb=true;
            foreach($tables as $table){
                $engine=$wpdb->get_var($wpdb->prepare("SELECT ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME=%s",$table));
                if(strtolower((string)$engine)!=='innodb'){$all_innodb=false;break;}
            }
            if(empty($missing)&&$all_innodb)update_option('avk_wallet_schema_version','1.0.9',false);
            else error_log('Avaye Kavir wallet schema migration 1.0.7 failed; missing ledger columns: '.implode(',',$missing).'; '.$wpdb->last_error);
        }
    }
    public static function activate(){
        global $wpdb; require_once ABSPATH.'wp-admin/includes/upgrade.php'; $cc=$wpdb->get_charset_collate();
        $w=$wpdb->prefix.'avk_wallets'; $l=$wpdb->prefix.'avk_wallet_ledger'; $d=$wpdb->prefix.'avk_withdrawals'; $r=$wpdb->prefix.'avk_referrals';
        dbDelta("CREATE TABLE $w (uid varchar(80) NOT NULL, phone varchar(20) NOT NULL, referral_code varchar(20) NOT NULL, balance bigint NOT NULL DEFAULT 0, total_earned bigint NOT NULL DEFAULT 0, successful_referrals int NOT NULL DEFAULT 0, created_at datetime NOT NULL, PRIMARY KEY  (uid), UNIQUE KEY phone (phone), UNIQUE KEY referral_code (referral_code)) $cc;");
        dbDelta("CREATE TABLE $l (id bigint unsigned NOT NULL AUTO_INCREMENT, uid varchar(80) NOT NULL, type varchar(30) NOT NULL, amount bigint NOT NULL, description varchar(255) NOT NULL, related_uid varchar(80) NULL, reference_key varchar(100) NOT NULL DEFAULT '', created_at datetime NOT NULL, PRIMARY KEY  (id), UNIQUE KEY reference_key (reference_key), KEY uid_created (uid,created_at)) $cc;");
        dbDelta("CREATE TABLE $d (id bigint unsigned NOT NULL AUTO_INCREMENT, uid varchar(80) NOT NULL, amount bigint NOT NULL, card_number varchar(30) NOT NULL, card_holder varchar(120) NOT NULL, status varchar(20) NOT NULL DEFAULT 'pending', admin_note text NULL, created_at datetime NOT NULL, updated_at datetime NOT NULL, PRIMARY KEY  (id), KEY status_created (status,created_at), KEY uid (uid)) $cc;");
        dbDelta("CREATE TABLE $r (id bigint unsigned NOT NULL AUTO_INCREMENT, invitee_uid varchar(80) NOT NULL, inviter_uid varchar(80) NOT NULL, created_at datetime NOT NULL, PRIMARY KEY  (id), UNIQUE KEY invitee_uid (invitee_uid), KEY inviter_uid (inviter_uid)) $cc;");
        foreach(array($w,$l,$d,$r) as $table){
            $wpdb->query("ALTER TABLE `$table` ENGINE=InnoDB");
        }
    }
    public function invite_landing(){
        $path=(string)parse_url(isset($_SERVER['REQUEST_URI'])?$_SERVER['REQUEST_URI']:'/',PHP_URL_PATH);
        if(!preg_match('#^/i/([A-Za-z0-9]{8})/?$#',$path,$m))return;
        global $wpdb;
        $code=strtoupper($m[1]);
        $exists=$wpdb->get_var($wpdb->prepare("SELECT uid FROM {$this->wallets} WHERE referral_code=%s",$code));
        status_header($exists?200:404);
        nocache_headers();
        $download='https://github.com/Mohsen5921/avaye-kavir-music/releases/latest/download/app-release.apk';
        $safe_code=esc_html($code);
        $safe_download=esc_url($download);
        header('Content-Type: text/html; charset=utf-8');
        echo '<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>دعوت به آوای کویر</title><style>body{margin:0;background:#100e0b;color:#f7e4b5;font-family:Tahoma,Arial,sans-serif;display:grid;place-items:center;min-height:100vh}.card{width:min(88%,440px);padding:28px;background:#1b1710;border:1px solid #a98745;border-radius:20px;text-align:center;box-sizing:border-box}h1{font-size:23px}p{line-height:2;color:#eee}.code{direction:ltr;font-size:28px;letter-spacing:4px;padding:14px;background:#090807;border-radius:12px;color:#ffd978;margin:18px 0}a,button{display:block;width:100%;box-sizing:border-box;padding:14px;margin-top:12px;border:0;border-radius:10px;background:#ffd978;color:#17120a;font-weight:bold;font-size:16px;text-decoration:none}</style><main class="card"><h1>🎶 دعوت به آوای کویر</h1>';
        if(!$exists){echo '<p>این لینک دعوت معتبر نیست یا کد آن پیدا نشد.</p>';}
        else{echo '<p>با نصب آوای کویر، از کد دعوت دوستتان استفاده کنید.</p><div class="code">'.$safe_code.'</div><button type="button" onclick="navigator.clipboard.writeText(this.previousElementSibling.textContent).then(()=>this.textContent=\'کپی شد\')">کپی کد دعوت</button><a href="'.$safe_download.'">دانلود مستقیم برنامه (APK)</a><p>پس از نصب، برنامه را باز کنید و کد بالا را در بخش کد دعوت وارد کنید. اگر برنامه از قبل نصب است، همین لینک را با گوشی باز کنید.</p>';}
        echo '</main></html>';
        exit;
    }

    public function routes(){
        register_rest_route(self::NS,'/wallet',array('methods'=>'GET','callback'=>array($this,'wallet'),'permission_callback'=>'__return_true'));
        register_rest_route(self::NS,'/wallet/transactions',array('methods'=>'GET','callback'=>array($this,'transactions'),'permission_callback'=>'__return_true'));
        register_rest_route(self::NS,'/wallet/referral/apply',array('methods'=>'POST','callback'=>array($this,'apply_referral'),'permission_callback'=>'__return_true'));
        register_rest_route(self::NS,'/wallet/withdraw',array('methods'=>'POST','callback'=>array($this,'withdraw'),'permission_callback'=>'__return_true'));
    }
    private function auth($request){
        $h=(string)$request->get_header('authorization'); if(!$h&&isset($_SERVER['HTTP_AUTHORIZATION']))$h=(string)$_SERVER['HTTP_AUTHORIZATION'];
        if(!preg_match('/Bearer\\s+([a-f0-9]{64})/i',$h,$m))return new WP_Error('avk_auth_required','نشست ورود معتبر نیست.',array('status'=>401));
        $token=strtolower($m[1]); $key='avk_phone_session_'.hash_hmac('sha256',$token,wp_salt('auth')); $s=get_transient($key);
        if(!is_array($s)||empty($s['uid'])||empty($s['phone']))return new WP_Error('avk_session_expired','اعتبار ورود پایان یافته است؛ دوباره وارد شوید.',array('status'=>401));
        return $s;
    }
    private function code_for($uid){return strtoupper(substr(hash_hmac('sha256',$uid,wp_salt('secure_auth')),0,8));}
    private function ensure_wallet($s){
        global $wpdb; $uid=sanitize_text_field($s['uid']); $phone=preg_replace('/\\D+/','',(string)$s['phone']);
        $row=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE uid=%s",$uid),ARRAY_A);
        if(!$row && $phone!==''){
            $by_phone=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE phone=%s",$phone),ARRAY_A);
            if($by_phone && empty($by_phone['uid'])){
                $wpdb->update($this->wallets,array('uid'=>$uid),array('phone'=>$phone));
                $row=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE uid=%s",$uid),ARRAY_A);
            } elseif($by_phone && $by_phone['uid']===$uid) {
                $row=$by_phone;
            }
        }
        if($row){
            if(empty($row['referral_code'])){
                $wpdb->update($this->wallets,array('referral_code'=>$this->code_for($uid)),array('uid'=>$uid));
                $row=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE uid=%s",$uid),ARRAY_A);
            }
            return $row;
        }
        $wpdb->query($wpdb->prepare("INSERT IGNORE INTO {$this->wallets} (uid,phone,referral_code,balance,total_earned,successful_referrals,created_at) VALUES (%s,%s,%s,0,0,0,%s)",$uid,$phone,$this->code_for($uid),current_time('mysql')));
        return $wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE uid=%s",$uid),ARRAY_A);
    }
    private function payload($r){return array('balance'=>(int)$r['balance'],'total_earned'=>(int)$r['total_earned'],'referral_code'=>$r['referral_code'],'successful_referrals'=>(int)$r['successful_referrals'],'referrals_remaining'=>max(0,$this->referral_limit()-(int)$r['successful_referrals']),'max_referrals'=>$this->referral_limit(),'reward_per_referral'=>$this->reward_amount(),'max_reward'=>$this->reward_amount()*$this->referral_limit(),'minimum_withdrawal'=>self::MIN_WITHDRAWAL);}
    public function wallet($req){$s=$this->auth($req);if(is_wp_error($s))return $s;$r=$this->ensure_wallet($s);if(!$r)return new WP_Error('avk_wallet','ساخت کیف پول ناموفق بود.',array('status'=>500));return rest_ensure_response(array('success'=>true,'wallet'=>$this->payload($r)));}
    public function transactions($req){
        global $wpdb;$s=$this->auth($req);if(is_wp_error($s))return $s;$this->ensure_wallet($s);
        $rows=$wpdb->get_results($wpdb->prepare("SELECT id,type,amount,description,created_at FROM {$this->ledger} WHERE uid=%s ORDER BY id DESC LIMIT 100",$s['uid']),ARRAY_A);
        return rest_ensure_response(array('success'=>true,'items'=>$rows?:array()));
    }
    public function apply_referral($req){
        global $wpdb;$s=$this->auth($req);if(is_wp_error($s))return $s;
        $uid=sanitize_text_field($s['uid']);$phone=preg_replace('/\\D+/','',(string)$s['phone']);$code=strtoupper(sanitize_text_field((string)$req->get_param('code')));
        if(!preg_match('/^[A-Z0-9]{8}$/',$code))return new WP_Error('avk_referral_invalid','کد دعوت معتبر نیست.',array('status'=>400));
        $rk='avk_ref_try_'.hash('sha256',$uid);$tries=(int)get_transient($rk);if($tries>=12)return new WP_Error('avk_ref_rate','تعداد تلاش‌ها زیاد است؛ بعداً دوباره امتحان کنید.',array('status'=>429));set_transient($rk,$tries+1,HOUR_IN_SECONDS);
        $wpdb->query('START TRANSACTION');
        try{
            $mine=$this->ensure_wallet($s);if(!$mine)throw new Exception('ساخت کیف پول انجام نشد.');
            $mine=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE uid=%s FOR UPDATE",$uid),ARRAY_A);
            $inv=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE referral_code=%s FOR UPDATE",$code),ARRAY_A);
            if(!$inv)throw new Exception('کد دعوت پیدا نشد.');
            if($inv['uid']===$uid||$inv['phone']===$phone)throw new Exception('استفاده از کد دعوت خودتان مجاز نیست.');
            if((int)$inv['successful_referrals']>=$this->referral_limit())throw new Exception('سقف دعوت موفق این کد تکمیل شده است.');
            if($wpdb->insert($this->referrals,array('invitee_uid'=>$uid,'inviter_uid'=>$inv['uid'],'created_at'=>current_time('mysql')))!==1)throw new Exception('این حساب قبلاً از کد دعوت استفاده کرده است.');
            $reward=$this->reward_amount();
            if($reward<=0)throw new Exception('پاداش دعوت در حال حاضر غیرفعال است.');
            if($wpdb->query($wpdb->prepare("UPDATE {$this->wallets} SET balance=balance+%d,total_earned=total_earned+%d,successful_referrals=successful_referrals+1 WHERE uid=%s AND successful_referrals<%d",$reward,$reward,$inv['uid'],$this->referral_limit()))!==1)throw new Exception('ظرفیت دعوت تکمیل شده یا ثبت پاداش ناموفق بود.');
            $a=$wpdb->insert($this->ledger,array('uid'=>$inv['uid'],'type'=>'referral_reward','amount'=>$reward,'description'=>'پاداش دعوت موفق','related_uid'=>$uid,'reference_key'=>'referral_reward_'.hash('sha256',$uid.'|'.$inv['uid']),'created_at'=>current_time('mysql')));
            if($a!==1)throw new Exception('ثبت تراکنش پاداش ناموفق بود: '.($wpdb->last_error?:'خطای پایگاه داده'));
            $wpdb->query('COMMIT');return rest_ensure_response(array('success'=>true,'message'=>'کد دعوت با موفقیت ثبت شد.'));
        }catch(Exception $e){$wpdb->query('ROLLBACK');return new WP_Error('avk_referral_rejected',$e->getMessage(),array('status'=>400));}
    }
    public function withdraw($req){
        global $wpdb;$s=$this->auth($req);if(is_wp_error($s))return $s;$this->ensure_wallet($s);
        $amount=absint($req->get_param('amount'));$card=preg_replace('/\\D+/','',(string)$req->get_param('card_number'));$holder=sanitize_text_field((string)$req->get_param('card_holder'));
        if($amount<self::MIN_WITHDRAWAL)return new WP_Error('avk_withdraw_min','حداقل مبلغ برداشت ۳۰٬۰۰۰ تومان است.',array('status'=>400));
        if(!preg_match('/^[0-9]{16}$/',$card)||mb_strlen($holder)<3)return new WP_Error('avk_withdraw_card','شماره کارت ۱۶ رقمی و نام صاحب کارت را کامل وارد کنید.',array('status'=>400));
        if($wpdb->query('START TRANSACTION')===false)return new WP_Error('avk_withdraw_db','آغاز تراکنش برداشت در پایگاه داده ناموفق بود. لطفاً بعداً دوباره تلاش کنید.',array('status'=>500));
        $row=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->wallets} WHERE uid=%s FOR UPDATE",$s['uid']),ARRAY_A);
        if(!$row||(int)$row['balance']<$amount){$wpdb->query('ROLLBACK');return new WP_Error('avk_balance_low','موجودی کیف پول کافی نیست.',array('status'=>400));}
        $u=$wpdb->query($wpdb->prepare("UPDATE {$this->wallets} SET balance=balance-%d WHERE uid=%s AND balance>=%d",$amount,$s['uid'],$amount));
        $a=$wpdb->insert($this->withdrawals,array('uid'=>$s['uid'],'amount'=>$amount,'card_number'=>$card,'card_holder'=>$holder,'status'=>'pending','created_at'=>current_time('mysql'),'updated_at'=>current_time('mysql')));
        $b=$wpdb->insert($this->ledger,array('uid'=>$s['uid'],'type'=>'withdraw_pending','amount'=>-$amount,'description'=>'رزرو مبلغ درخواست برداشت','reference_key'=>'withdrawal_pending_'.wp_generate_uuid4(),'created_at'=>current_time('mysql')));
        if($u!==1||$a!==1||$b!==1){
            $db_error=$wpdb->last_error;
            $wpdb->query('ROLLBACK');
            return new WP_Error('avk_withdraw_failed','ثبت درخواست برداشت کامل نشد و تغییرات لغو شد.'.($db_error?' جزئیات: '.$db_error:''),array('status'=>500));
        }
        if($wpdb->query('COMMIT')===false){
            $db_error=$wpdb->last_error;
            $wpdb->query('ROLLBACK');
            return new WP_Error('avk_withdraw_commit_failed','تأیید نهایی برداشت در پایگاه داده ناموفق بود.'.($db_error?' جزئیات: '.$db_error:''),array('status'=>500));
        }
        return rest_ensure_response(array('success'=>true,'message'=>'درخواست برداشت شما با موفقیت ثبت شد. مبلغ از موجودی کیف پول رزرو شده و پس از تأیید مدیریت به کارت ثبت‌شده واری خواهد شد.'));
    }
    public function admin_menu(){add_menu_page('کیف پول آوای کویر','کیف پول آوای کویر','manage_options','avk-wallet-referrals',array($this,'admin_page'),'dashicons-money-alt',58);}
    public function admin_page(){
        if(!current_user_can('manage_options'))return;global $wpdb;
        if(isset($_POST['avk_save_referral_settings'])&&check_admin_referer('avk_referral_settings')){
            update_option('avk_wallet_max_referrals',min(10000,max(0,absint($_POST['max_referrals']??3))),false);
            update_option('avk_wallet_reward_per_referral',min(100000000,max(0,absint($_POST['reward_per_referral']??30000))),false);
            echo '<div class="notice notice-success"><p>تنظیمات دعوت ذخیره شد.</p></div>';
        }
        if(isset($_POST['avk_reset_invitee'])&&check_admin_referer('avk_reset_invitee')){
            $identifier=sanitize_text_field(wp_unslash($_POST['invitee_identifier']??''));
            $target=$wpdb->get_row($wpdb->prepare("SELECT uid,phone FROM {$this->wallets} WHERE uid=%s OR phone=%s LIMIT 1",$identifier,preg_replace('/\\D+/','',$identifier)),ARRAY_A);
            if($target){
                $deleted=$wpdb->delete($this->referrals,array('invitee_uid'=>$target['uid']),array('%s'));
                if($deleted===1)echo '<div class="notice notice-success"><p>امکان ثبت دوباره کد دعوت برای این کاربر فعال شد. پاداش قبلی و سوابق دعوت‌کننده قبلی حفظ شد.</p></div>';
                else echo '<div class="notice notice-warning"><p>برای این کاربر سابقه کد دعوتی پیدا نشد؛ تغییری انجام نشد.</p></div>';
            } else echo '<div class="notice notice-error"><p>کاربری با این شناسه یا شماره موبایل پیدا نشد.</p></div>';
        }
        if(isset($_POST['avk_withdraw_action'],$_POST['withdraw_id'])&&check_admin_referer('avk_withdraw_review')){
            $id=absint($_POST['withdraw_id']);$action=sanitize_key($_POST['avk_withdraw_action']);$note=isset($_POST['admin_note'])?sanitize_textarea_field(wp_unslash($_POST['admin_note'])):'';
            if(in_array($action,array('paid','rejected','delete'),true)){
                $wpdb->query('START TRANSACTION');
                $item=$wpdb->get_row($wpdb->prepare("SELECT * FROM {$this->withdrawals} WHERE id=%d FOR UPDATE",$id),ARRAY_A);
                if($item){
                    if($action==='delete'){
                        // Pending requests have reserved funds: return them before removing the request.
                        if($item['status']==='pending'){
                            $u=$wpdb->query($wpdb->prepare("UPDATE {$this->wallets} SET balance=balance+%d WHERE uid=%s",$item['amount'],$item['uid']));
                            $l=$wpdb->insert($this->ledger,array('uid'=>$item['uid'],'type'=>'withdraw_refund','amount'=>$item['amount'],'description'=>'بازگشت وجه با حذف درخواست برداشت','reference_key'=>'withdrawal_refund_'.$id.'_'.wp_generate_uuid4(),'created_at'=>current_time('mysql')));
                            if($u!==1||$l!==1){$wpdb->query('ROLLBACK');$item=null;}
                        }
                        if($item){
                            $deleted=$wpdb->delete($this->withdrawals,array('id'=>$id),array('%d'));
                            if($deleted===1)$wpdb->query('COMMIT');else $wpdb->query('ROLLBACK');
                        }
                    } elseif($item['status']==='pending') {
                        if($action==='paid'){
                            $changed=$wpdb->update($this->withdrawals,array('status'=>'paid','admin_note'=>$note,'updated_at'=>current_time('mysql')),array('id'=>$id,'status'=>'pending'));
                            $logged=$wpdb->insert($this->ledger,array('uid'=>$item['uid'],'type'=>'withdraw_paid','amount'=>0,'description'=>'درخواست برداشت تأیید شد'.($note!==''?'؛ توضیح مدیریت: '.$note:''),'reference_key'=>'withdrawal_paid_'.$id,'created_at'=>current_time('mysql')));
                            if($changed===1&&$logged===1)$wpdb->query('COMMIT');else $wpdb->query('ROLLBACK');
                        } else {
                            $u=$wpdb->query($wpdb->prepare("UPDATE {$this->wallets} SET balance=balance+%d WHERE uid=%s",$item['amount'],$item['uid']));
                            $l=$wpdb->insert($this->ledger,array('uid'=>$item['uid'],'type'=>'withdraw_refund','amount'=>$item['amount'],'description'=>'درخواست برداشت رد شد و مبلغ بازگشت داده شد'.($note!==''?'؛ دلیل رد: '.$note:''),'reference_key'=>'withdrawal_refund_'.$id.'_'.wp_generate_uuid4(),'created_at'=>current_time('mysql')));
                            $d=$wpdb->update($this->withdrawals,array('status'=>'rejected','admin_note'=>$note,'updated_at'=>current_time('mysql')),array('id'=>$id,'status'=>'pending'));
                            if($u===1&&$l===1&&$d===1)$wpdb->query('COMMIT');else $wpdb->query('ROLLBACK');
                        }
                    } else {$wpdb->query('ROLLBACK');}
                } else {$wpdb->query('ROLLBACK');}
            }
        }
        $rows=$wpdb->get_results("SELECT * FROM {$this->withdrawals} ORDER BY id DESC LIMIT 200",ARRAY_A);
        $max_referrals=$this->referral_limit();$reward_amount=$this->reward_amount();
        echo '<div class="wrap"><h1>مدیریت کیف پول و دعوت آوای کویر</h1><h2>تنظیمات پاداش دعوت</h2><form method="post" style="max-width:520px;background:#fff;padding:16px;border:1px solid #ddd">';
        wp_nonce_field('avk_referral_settings');
        echo '<p><label>حداکثر دعوت موفق برای هر کاربر<br><input type="number" min="0" max="10000" name="max_referrals" value="'.esc_attr($max_referrals).'" class="regular-text"></label></p><p><label>مبلغ پاداش هر دعوت (تومان)<br><input type="number" min="0" name="reward_per_referral" value="'.esc_attr($reward_amount).'" class="regular-text"></label></p><p><button class="button button-primary" name="avk_save_referral_settings" value="1">ذخیره تنظیمات دعوت</button></p></form>';
        echo '<h2>فعال‌کردن دوباره کد دعوت برای یک کاربر</h2><p>شناسه کاربر یا شماره موبایل را وارد کنید. پاداش و سوابق دعوت قبلی حذف نمی‌شود؛ فقط اتصال کد دعوت قبلی این کاربر آزاد می‌شود.</p><form method="post" style="max-width:520px;background:#fff;padding:16px;border:1px solid #ddd">';
        wp_nonce_field('avk_reset_invitee');
        echo '<p><input type="text" name="invitee_identifier" required class="regular-text" placeholder="شناسه کاربر یا شماره موبایل"></p><p><button class="button" name="avk_reset_invitee" value="1" onclick="return confirm(\'امکان ثبت دوباره کد دعوت برای این کاربر فعال شود؟ پاداش قبلی حفظ خواهد شد.\')">ریست کد دعوت این کاربر</button></p></form>';
        echo '<h2>درخواست‌های برداشت کیف پول</h2><p>پس از واریز دستی، «پرداخت شد» را بزنید؛ در صورت رد درخواست، مبلغ به کیف پول برمی‌گردد.</p><table class="widefat striped"><thead><tr><th>کاربر</th><th>مبلغ (تومان)</th><th>شماره کارت</th><th>صاحب کارت</th><th>وضعیت</th><th>عملیات</th></tr></thead><tbody>';
        foreach($rows as $r){echo '<tr><td>'.esc_html($r['uid']).'</td><td>'.number_format_i18n((int)$r['amount']).'</td><td>'.esc_html($r['card_number']).'</td><td>'.esc_html($r['card_holder']).'</td><td>'.esc_html($r['status']).'</td><td>';echo '<form method="post" style="min-width:220px" onsubmit="return this.avk_withdraw_action.value!==\\'delete\\'||confirm(\\'درخواست حذف شود؟ اگر وضعیت در انتظار بررسی باشد، مبلغ به کیف پول کاربر بازگردانده می‌شود.\\')">';wp_nonce_field('avk_withdraw_review');echo '<input type="hidden" name="withdraw_id" value="'.(int)$r['id'].'">';if($r['status']==='pending'){echo '<textarea name="admin_note" rows="2" style="width:100%;margin:4px 0" placeholder="توضیح پذیرش یا دلیل رد درخواست (در اپ نمایش داده می‌شود)"></textarea><button class="button button-primary" name="avk_withdraw_action" value="paid">تأیید / پرداخت شد</button> <button class="button" name="avk_withdraw_action" value="rejected">رد و بازگشت وجه</button> ';}elseif(!empty($r['admin_note'])){echo '<small>'.esc_html($r['admin_note']).'</small>';}echo '<button class="button button-link-delete" name="avk_withdraw_action" value="delete">حذف</button></form>';echo '</td></tr>';}
        if(!$rows)echo '<tr><td colspan="6">درخواستی ثبت نشده است.</td></tr>';echo '</tbody></table></div>';
    }
}
register_activation_hook(__FILE__,array('AVK_Wallet_Referrals','activate'));
AVK_Wallet_Referrals::boot();

