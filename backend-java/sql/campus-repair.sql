-- Run once, after the official RuoYi and Quartz schemas, in an EMPTY database.
CREATE TABLE cr_profiles (
 id BIGINT PRIMARY KEY AUTO_INCREMENT, sys_user_id BIGINT NOT NULL UNIQUE,
 skill VARCHAR(255), created_at BIGINT NOT NULL,
 CONSTRAINT fk_profile_sys FOREIGN KEY(sys_user_id) REFERENCES sys_user(user_id)
) ENGINE=InnoDB;
CREATE OR REPLACE VIEW cr_users AS
SELECT p.id,p.sys_user_id,s.user_name AS username,s.password AS password_hash,s.nick_name AS name,
 CASE WHEN s.user_id=1 OR EXISTS(SELECT 1 FROM sys_user_role ur JOIN sys_role r ON ur.role_id=r.role_id WHERE ur.user_id=s.user_id AND r.role_key IN ('admin','repair_admin') AND r.status='0') THEN 'admin'
 WHEN EXISTS(SELECT 1 FROM sys_user_role ur JOIN sys_role r ON ur.role_id=r.role_id WHERE ur.user_id=s.user_id AND r.role_key='repair_worker' AND r.status='0') THEN 'worker' ELSE 'reporter' END AS role,
 s.phonenumber AS phone,p.skill,p.created_at FROM cr_profiles p JOIN sys_user s ON p.sys_user_id=s.user_id WHERE s.del_flag='0';
CREATE TABLE cr_locations(id BIGINT PRIMARY KEY AUTO_INCREMENT,building VARCHAR(100) NOT NULL,room VARCHAR(100) NOT NULL,UNIQUE(building,room)) ENGINE=InnoDB;
CREATE TABLE cr_materials(id BIGINT PRIMARY KEY AUTO_INCREMENT,name VARCHAR(100) NOT NULL UNIQUE,unit VARCHAR(30) NOT NULL) ENGINE=InnoDB;
CREATE TABLE cr_orders (
 id BIGINT PRIMARY KEY AUTO_INCREMENT,order_no VARCHAR(64) NOT NULL UNIQUE,
 reporter_id BIGINT NOT NULL,worker_id BIGINT,location_id BIGINT,location_text VARCHAR(200),lat DOUBLE,lng DOUBLE,
 category VARCHAR(30) NOT NULL,description VARCHAR(500) NOT NULL,priority VARCHAR(12) NOT NULL DEFAULT 'normal',status VARCHAR(16) NOT NULL DEFAULT 'open',
 ai_category VARCHAR(30),ai_confidence DOUBLE,ai_summary VARCHAR(500),overdue INT NOT NULL DEFAULT 0,warned INT NOT NULL DEFAULT 0,urge_count INT NOT NULL DEFAULT 0,
 created_at BIGINT NOT NULL,assigned_at BIGINT,started_at BIGINT,done_at BIGINT,due_at BIGINT NOT NULL,
 INDEX idx_cr_status(status,due_at), INDEX idx_cr_reporter(reporter_id),INDEX idx_cr_worker(worker_id),
 FOREIGN KEY(reporter_id) REFERENCES cr_profiles(id),FOREIGN KEY(worker_id) REFERENCES cr_profiles(id),FOREIGN KEY(location_id) REFERENCES cr_locations(id),
 CHECK(priority IN ('normal','urgent')),CHECK(status IN ('pending','open','assigned','processing','done','reviewed')),
 CHECK(overdue IN(0,1)),CHECK(warned IN(0,1)),CHECK(urge_count>=0),CHECK(lat IS NULL OR lat BETWEEN -90 AND 90),CHECK(lng IS NULL OR lng BETWEEN -180 AND 180),CHECK(ai_confidence IS NULL OR ai_confidence BETWEEN 0 AND 1)
) ENGINE=InnoDB;
CREATE TABLE cr_order_photos(id BIGINT PRIMARY KEY AUTO_INCREMENT,order_id BIGINT NOT NULL,kind VARCHAR(12) NOT NULL,path VARCHAR(255) NOT NULL,created_at BIGINT NOT NULL,FOREIGN KEY(order_id) REFERENCES cr_orders(id),CHECK(kind IN('report','repair'))) ENGINE=InnoDB;
CREATE TABLE cr_order_logs(id BIGINT PRIMARY KEY AUTO_INCREMENT,order_id BIGINT NOT NULL,actor_id BIGINT,action VARCHAR(100) NOT NULL,note TEXT,created_at BIGINT NOT NULL,INDEX(order_id),FOREIGN KEY(order_id) REFERENCES cr_orders(id),FOREIGN KEY(actor_id) REFERENCES cr_profiles(id)) ENGINE=InnoDB;
CREATE TABLE cr_order_materials(id BIGINT PRIMARY KEY AUTO_INCREMENT,order_id BIGINT NOT NULL,material_id BIGINT NOT NULL,quantity INT NOT NULL,created_at BIGINT NOT NULL,FOREIGN KEY(order_id) REFERENCES cr_orders(id),FOREIGN KEY(material_id) REFERENCES cr_materials(id),CHECK(quantity BETWEEN 1 AND 999)) ENGINE=InnoDB;
CREATE TABLE cr_attendance(id BIGINT PRIMARY KEY AUTO_INCREMENT,worker_id BIGINT NOT NULL,order_id BIGINT NOT NULL,lat DOUBLE,lng DOUBLE,created_at BIGINT NOT NULL,FOREIGN KEY(worker_id) REFERENCES cr_profiles(id),FOREIGN KEY(order_id) REFERENCES cr_orders(id),CHECK(lat IS NULL OR lat BETWEEN -90 AND 90),CHECK(lng IS NULL OR lng BETWEEN -180 AND 180)) ENGINE=InnoDB;
CREATE TABLE cr_reviews(id BIGINT PRIMARY KEY AUTO_INCREMENT,order_id BIGINT NOT NULL UNIQUE,reporter_id BIGINT NOT NULL,worker_id BIGINT NOT NULL,rating INT NOT NULL,comment VARCHAR(300),created_at BIGINT NOT NULL,FOREIGN KEY(order_id) REFERENCES cr_orders(id),FOREIGN KEY(reporter_id) REFERENCES cr_profiles(id),FOREIGN KEY(worker_id) REFERENCES cr_profiles(id),CHECK(rating BETWEEN 1 AND 5)) ENGINE=InnoDB;
CREATE TABLE cr_notifications(id BIGINT PRIMARY KEY AUTO_INCREMENT,user_id BIGINT NOT NULL,order_id BIGINT,type VARCHAR(40) NOT NULL,title VARCHAR(150) NOT NULL,body TEXT,is_read INT NOT NULL DEFAULT 0,created_at BIGINT NOT NULL,INDEX(user_id,is_read),FOREIGN KEY(user_id) REFERENCES cr_profiles(id),FOREIGN KEY(order_id) REFERENCES cr_orders(id),CHECK(is_read IN(0,1))) ENGINE=InnoDB;
CREATE TABLE cr_admin_audit(id BIGINT PRIMARY KEY AUTO_INCREMENT,actor_id BIGINT NOT NULL,actor_name VARCHAR(50) NOT NULL,action VARCHAR(40) NOT NULL,target_table VARCHAR(50) NOT NULL,target_id BIGINT NOT NULL,fields TEXT NOT NULL,created_at BIGINT NOT NULL) ENGINE=InnoDB;

INSERT INTO sys_role(role_id,role_name,role_key,role_sort,data_scope,status,del_flag,create_by,create_time) VALUES
 (100,'报修系统管理员','repair_admin',1,'1','0','0','migration',NOW()),
 (101,'维修人员','repair_worker',2,'1','0','0','migration',NOW()),
 (102,'报修人','repair_reporter',3,'1','0','0','migration',NOW());
INSERT INTO sys_menu(menu_id,menu_name,parent_id,order_num,path,component,is_frame,is_cache,menu_type,visible,status,perms,icon,create_by,create_time) VALUES
 (2000,'校园报修',0,0,'repair',NULL,1,0,'M','0','0','','education','migration',NOW()),
 (2001,'工单广场',2000,1,'orders','repair/orders',1,0,'C','0','0','repair:orders:list','list','migration',NOW()),
 (2002,'业务数据管理',2000,2,'data','repair/data',1,0,'C','0','0','repair:data:list','table','migration',NOW()),
 (2003,'维修绩效与考勤',2000,3,'workers','repair/workers',1,0,'C','0','0','repair:workers:list','peoples','migration',NOW());
-- Business administrators receive native system administration as requested.
INSERT INTO sys_role_menu(role_id,menu_id) SELECT 100,menu_id FROM sys_menu;
UPDATE sys_config SET config_value='false' WHERE config_key='sys.account.captchaEnabled';
UPDATE sys_dept SET dept_name='校园后勤中心' WHERE dept_id=100;
UPDATE sys_user SET status='1' WHERE user_id=2;
