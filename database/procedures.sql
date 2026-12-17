-- =====================================================================
--  AutoHub: procedures.sql
--  Functions, helper procedures, view, triggers and stored procedures.
--
--  RUN ORDER:  schema.sql -> seed.sql -> procedures.sql
--  (Load the seed BEFORE this file. The offer triggers below would
--   reject the seed's historical offers on already-closed requests.)
--
--  Run with:   mysql -u root -p autohub < procedures.sql
--  This file is re-runnable: every object is dropped before creation.
--
--  ERROR CODES
--  Every business-rule error is SQLSTATE '45000' with a custom code.
--  Java reads SQLException.getErrorCode() and maps it:
--     52001  validation failed        -> HTTP 400
--     52002  not found                -> HTTP 404
--     52003  not permitted            -> HTTP 403
--     52004  conflict / wrong state   -> HTTP 409
--
--  CONVENTIONS
--   * p_user_id is the logged-in user. Each procedure checks the role and
--     ownership itself, so the database enforces authorization too.
--   * Dealer-write procedures also refuse suspended dealerships.
--   * Public reads go through v_public_listing, which hides suspended
--     dealerships' cars and sold cars (while keeping RESERVED cars visible
--     with a Reserved flag).
--   * Any action on a car locks the car row first and runs
--     sp_settle_car_overdue so an expired eligibility or reservation can
--     never be used.
--   * Functions declare NO SQL / READS SQL DATA because MySQL (binary
--     logging is on by default) rejects functions without one of them.
--   * Text input parameters are declared wider than their columns on
--     purpose: an over-long value then reaches the procedure's own checks
--     and returns a clean 52001, instead of MySQL's raw "Data too long"
--     error (1406).
-- =====================================================================

USE autohub;

-- ---------------------------------------------------------------------
-- Drop everything first so the file can be re-run
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_car_price_log;
DROP TRIGGER IF EXISTS trg_offer_before_insert;
DROP TRIGGER IF EXISTS trg_offer_before_update;
DROP VIEW IF EXISTS v_public_listing;

DROP PROCEDURE IF EXISTS sp_raise;
DROP PROCEDURE IF EXISTS sp_log_activity;
DROP PROCEDURE IF EXISTS sp_require_role;
DROP PROCEDURE IF EXISTS sp_require_active_dealer;
DROP PROCEDURE IF EXISTS sp_validate_car_details;
DROP PROCEDURE IF EXISTS sp_resolve_car_configuration;
DROP PROCEDURE IF EXISTS sp_settle_car_overdue;
DROP PROCEDURE IF EXISTS sp_settle_and_delete_car;
DROP PROCEDURE IF EXISTS sp_register_customer;
DROP PROCEDURE IF EXISTS sp_change_password;
DROP PROCEDURE IF EXISTS sp_add_car;
DROP PROCEDURE IF EXISTS sp_update_car;
DROP PROCEDURE IF EXISTS sp_dealer_remove_car;
DROP PROCEDURE IF EXISTS sp_search_cars;
DROP PROCEDURE IF EXISTS sp_get_configuration_cars;
DROP PROCEDURE IF EXISTS sp_toggle_wishlist;
DROP PROCEDURE IF EXISTS sp_post_sell_request;
DROP PROCEDURE IF EXISTS sp_cancel_sell_request;
DROP PROCEDURE IF EXISTS sp_submit_offer;
DROP PROCEDURE IF EXISTS sp_withdraw_offer;
DROP PROCEDURE IF EXISTS sp_accept_offer;
DROP PROCEDURE IF EXISTS sp_cancel_offer_acceptance;
DROP PROCEDURE IF EXISTS sp_confirm_offer;
DROP PROCEDURE IF EXISTS sp_expire_old_requests;
DROP PROCEDURE IF EXISTS sp_submit_enquiry;
DROP PROCEDURE IF EXISTS sp_accept_enquiry;
DROP PROCEDURE IF EXISTS sp_decline_enquiry;
DROP PROCEDURE IF EXISTS sp_withdraw_enquiry;
DROP PROCEDURE IF EXISTS sp_close_enquiry;
DROP PROCEDURE IF EXISTS sp_grant_eligibility;
DROP PROCEDURE IF EXISTS sp_revoke_eligibility;
DROP PROCEDURE IF EXISTS sp_request_reservation;
DROP PROCEDURE IF EXISTS sp_accept_reservation;
DROP PROCEDURE IF EXISTS sp_decline_reservation;
DROP PROCEDURE IF EXISTS sp_create_reservation;
DROP PROCEDURE IF EXISTS sp_cancel_reservation;
DROP PROCEDURE IF EXISTS sp_mark_car_sold;
DROP PROCEDURE IF EXISTS sp_expire_buying_items;
DROP PROCEDURE IF EXISTS sp_dealer_inventory_report;
DROP PROCEDURE IF EXISTS sp_suspend_dealership;
DROP PROCEDURE IF EXISTS sp_reinstate_dealership;
DROP PROCEDURE IF EXISTS sp_admin_remove_car;
DROP PROCEDURE IF EXISTS sp_platform_stats;

DROP FUNCTION IF EXISTS fn_car_age;
DROP FUNCTION IF EXISTS fn_avg_market_price;
DROP FUNCTION IF EXISTS fn_price_position;
DROP FUNCTION IF EXISTS fn_dealership_is_active;
DROP FUNCTION IF EXISTS fn_user_role;
DROP FUNCTION IF EXISTS fn_user_dealership_id;

DELIMITER $$

-- =====================================================================
--  SECTION 1: FUNCTIONS
-- =====================================================================

-- Age is a derived attribute: it is never stored, always computed.
CREATE FUNCTION fn_car_age(p_year INT)
RETURNS INT
NO SQL
BEGIN
    RETURN YEAR(CURDATE()) - p_year;
END$$

-- Average price of comparable cars (same model and year) on public
-- inventory from active dealerships. Needs at least 2 such cars to be
-- a meaningful "market", otherwise returns NULL.
CREATE FUNCTION fn_avg_market_price(p_model_id INT UNSIGNED, p_year INT)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
    DECLARE v_avg DECIMAL(12,2) DEFAULT NULL;

    SELECT ROUND(AVG(c.price), 2)
      INTO v_avg
      FROM car c
      JOIN car_configuration cfg ON cfg.id = c.configuration_id
      JOIN dealership d         ON d.id   = c.dealership_id
     WHERE cfg.model_id = p_model_id
       AND cfg.year     = p_year
       AND c.status     IN ('AVAILABLE','RESERVED')
       AND d.status     = 'ACTIVE'
    HAVING COUNT(*) >= 2;

    RETURN v_avg;
END$$

-- Compares a car's price with its market average (+/- 5% is "at market").
CREATE FUNCTION fn_price_position(p_car_id INT UNSIGNED)
RETURNS VARCHAR(15)
READS SQL DATA
BEGIN
    DECLARE v_price DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_model INT UNSIGNED  DEFAULT NULL;
    DECLARE v_year  INT           DEFAULT NULL;
    DECLARE v_avg   DECIMAL(12,2) DEFAULT NULL;

    SELECT c.price, cfg.model_id, cfg.year
      INTO v_price, v_model, v_year
      FROM car c
      JOIN car_configuration cfg ON cfg.id = c.configuration_id
     WHERE c.id = p_car_id;

    SET v_avg = fn_avg_market_price(v_model, v_year);

    RETURN CASE
        WHEN v_price IS NULL OR v_avg IS NULL THEN 'NO_DATA'
        WHEN v_price < v_avg * 0.95           THEN 'BELOW_MARKET'
        WHEN v_price > v_avg * 1.05           THEN 'ABOVE_MARKET'
        ELSE 'AT_MARKET'
    END;
END$$

-- 1 if the dealership exists and is ACTIVE, otherwise 0.
CREATE FUNCTION fn_dealership_is_active(p_dealership_id INT UNSIGNED)
RETURNS TINYINT
READS SQL DATA
BEGIN
    RETURN EXISTS (SELECT 1 FROM dealership
                    WHERE id = p_dealership_id AND status = 'ACTIVE');
END$$

-- Helper: the user's role, or NULL if the user does not exist.
CREATE FUNCTION fn_user_role(p_user_id INT UNSIGNED)
RETURNS VARCHAR(10)
READS SQL DATA
BEGIN
    DECLARE v_role VARCHAR(10) DEFAULT NULL;
    SELECT role INTO v_role FROM user_account WHERE id = p_user_id;
    RETURN v_role;
END$$

-- Helper: the dealership a dealer user belongs to (NULL for others).
CREATE FUNCTION fn_user_dealership_id(p_user_id INT UNSIGNED)
RETURNS INT UNSIGNED
READS SQL DATA
BEGIN
    DECLARE v_id INT UNSIGNED DEFAULT NULL;
    SELECT dealership_id INTO v_id FROM user_account WHERE id = p_user_id;
    RETURN v_id;
END$$


-- =====================================================================
--  SECTION 2: INTERNAL HELPER PROCEDURES
--  Small building blocks that the real procedures call.
-- =====================================================================

-- Raises a business-rule error with a custom code (see the table above).
CREATE PROCEDURE sp_raise(IN p_code INT, IN p_message VARCHAR(128))
BEGIN
    SIGNAL SQLSTATE '45000'
        SET MYSQL_ERRNO = p_code, MESSAGE_TEXT = p_message;
END$$

-- The single place that writes to activity_log. p_user_id may be NULL
-- for system actions.
CREATE PROCEDURE sp_log_activity(
    IN p_user_id   INT UNSIGNED,
    IN p_entity    VARCHAR(30),
    IN p_entity_id INT UNSIGNED,
    IN p_action    VARCHAR(40),
    IN p_details   VARCHAR(255))
BEGIN
    INSERT INTO activity_log (user_id, entity, entity_id, action, details)
    VALUES (p_user_id, p_entity, p_entity_id, p_action, LEFT(p_details, 255));
END$$

-- Stops with 52002 / 52003 unless the user exists and has the role.
CREATE PROCEDURE sp_require_role(IN p_user_id INT UNSIGNED, IN p_role VARCHAR(10))
BEGIN
    DECLARE v_role VARCHAR(10);
    SET v_role = fn_user_role(p_user_id);

    IF v_role IS NULL THEN
        CALL sp_raise(52002, 'User not found');
    ELSEIF v_role <> p_role THEN
        CALL sp_raise(52003, CONCAT('Only ', LOWER(p_role), ' accounts can do this'));
    END IF;
END$$

-- The caller must be a dealer whose dealership is ACTIVE. Returns the
-- dealership id. This is the guard that blocks suspended dealers even if
-- they still hold a login session.
CREATE PROCEDURE sp_require_active_dealer(
    IN  p_user_id       INT UNSIGNED,
    OUT p_dealership_id INT UNSIGNED)
BEGIN
    CALL sp_require_role(p_user_id, 'DEALER');
    SET p_dealership_id = fn_user_dealership_id(p_user_id);

    IF fn_dealership_is_active(p_dealership_id) = 0 THEN
        CALL sp_raise(52003, 'Your dealership is suspended');
    END IF;
END$$

-- Shared validation for add-car, update-car and sell requests.
-- The upper limit of the year (not in the future) lives here because a
-- table CHECK cannot use CURDATE().
CREATE PROCEDURE sp_validate_car_details(
    IN p_model_id     INT UNSIGNED,
    IN p_year         INT,
    IN p_mileage      INT,
    IN p_price        DECIMAL(12,2),
    IN p_fuel         VARCHAR(255),
    IN p_transmission VARCHAR(255),
    IN p_color        VARCHAR(255))
BEGIN
    IF p_year IS NULL OR p_year < 1990 OR p_year > YEAR(CURDATE()) THEN
        CALL sp_raise(52001, 'Year must be between 1990 and the current year');
    ELSEIF p_mileage IS NULL OR p_mileage < 0 THEN
        CALL sp_raise(52001, 'Mileage must be 0 or more');
    ELSEIF p_price IS NULL OR p_price <= 0 THEN
        CALL sp_raise(52001, 'Price must be greater than 0');
    ELSEIF p_fuel IS NULL
           OR p_fuel NOT IN ('PETROL','DIESEL','CNG','ELECTRIC','HYBRID') THEN
        CALL sp_raise(52001, 'Fuel must be PETROL, DIESEL, CNG, ELECTRIC or HYBRID');
    ELSEIF p_transmission IS NULL
           OR p_transmission NOT IN ('MANUAL','AUTOMATIC') THEN
        CALL sp_raise(52001, 'Transmission must be MANUAL or AUTOMATIC');
    ELSEIF p_color IS NULL OR TRIM(p_color) = '' OR CHAR_LENGTH(p_color) > 30 THEN
        CALL sp_raise(52001, 'Color is required (max 30 characters)');
    ELSEIF NOT EXISTS (SELECT 1 FROM model WHERE id = p_model_id) THEN
        CALL sp_raise(52002, 'Model not found');
    END IF;
END$$

-- Finds an existing car_configuration row for the given specifications,
-- or creates it if none exists yet. Handles concurrent inserts safely
-- via a 1062 CONTINUE handler so caller 1062 handlers are not triggered.
CREATE PROCEDURE sp_resolve_car_configuration(
    IN  p_model_id         INT UNSIGNED,
    IN  p_year             INT,
    IN  p_fuel             VARCHAR(255),
    IN  p_transmission     VARCHAR(255),
    IN  p_color            VARCHAR(255),
    OUT p_configuration_id INT UNSIGNED)
BEGIN
    DECLARE v_clean_color VARCHAR(30);

    DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

    DECLARE CONTINUE HANDLER FOR 1062
    BEGIN
        SELECT id INTO p_configuration_id
          FROM car_configuration
         WHERE model_id     = p_model_id
           AND year         = p_year
           AND fuel         = p_fuel
           AND transmission = p_transmission
           AND color        = v_clean_color
         LIMIT 1
           FOR SHARE;
    END;

    SET v_clean_color      = TRIM(p_color);
    SET p_configuration_id = NULL;

    SELECT id INTO p_configuration_id
      FROM car_configuration
     WHERE model_id     = p_model_id
       AND year         = p_year
       AND fuel         = p_fuel
       AND transmission = p_transmission
       AND color        = v_clean_color
     LIMIT 1;

    IF p_configuration_id IS NULL THEN
        INSERT INTO car_configuration (model_id, year, fuel, transmission, color)
        VALUES (p_model_id, p_year, p_fuel, p_transmission, v_clean_color);

        IF p_configuration_id IS NULL THEN
            SET p_configuration_id = LAST_INSERT_ID();
        END IF;
    END IF;
END$$

-- Lazy settlement for a single car. Must be called inside a transaction
-- AFTER locking the car row FOR UPDATE. Settles any overdue 24h
-- eligibility or overdue 72h reservation on p_car_id so an expired item
-- can never be used. Logs system actions with user_id = NULL.
CREATE PROCEDURE sp_settle_car_overdue(IN p_car_id INT UNSIGNED)
BEGIN
    DECLARE v_enq_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_res_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_res_enq_id INT UNSIGNED DEFAULT NULL;

    DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

    -- 1. Overdue 24-hour eligibility -> EXPIRED, enquiry CLOSED (ELIGIBILITY_EXPIRED)
    SELECT id INTO v_enq_id
      FROM enquiry
     WHERE car_id = p_car_id
       AND eligibility_status = 'ACTIVE'
       AND eligibility_expires_at <= NOW()
     LIMIT 1
       FOR UPDATE;

    IF v_enq_id IS NOT NULL THEN
        UPDATE enquiry
           SET eligibility_status = 'EXPIRED',
               status             = 'CLOSED',
               close_reason       = 'ELIGIBILITY_EXPIRED'
         WHERE id = v_enq_id;

        CALL sp_log_activity(NULL, 'ENQUIRY', v_enq_id, 'ELIGIBILITY_EXPIRED',
                             CONCAT('24h eligibility expired for car ', p_car_id));
        CALL sp_log_activity(NULL, 'ENQUIRY', v_enq_id, 'ENQUIRY_CLOSED',
                             CONCAT('Closed (ELIGIBILITY_EXPIRED) for car ', p_car_id));
    END IF;

    -- 2. Overdue 72-hour reservation -> EXPIRED, enquiry CLOSED (RESERVATION_EXPIRED), car AVAILABLE
    SELECT id, enquiry_id INTO v_res_id, v_res_enq_id
      FROM reservation
     WHERE car_id = p_car_id
       AND status = 'ACTIVE'
       AND expires_at <= NOW()
     LIMIT 1
       FOR UPDATE;

    IF v_res_id IS NOT NULL THEN
        UPDATE reservation
           SET status = 'EXPIRED'
         WHERE id = v_res_id;

        UPDATE enquiry
           SET status       = 'CLOSED',
               close_reason = 'RESERVATION_EXPIRED'
         WHERE id = v_res_enq_id;

        UPDATE car
           SET status = 'AVAILABLE'
         WHERE id = p_car_id AND status = 'RESERVED';

        CALL sp_log_activity(NULL, 'RESERVATION', v_res_id, 'RESERVATION_EXPIRED',
                             CONCAT('72h reservation expired for car ', p_car_id));
        CALL sp_log_activity(NULL, 'ENQUIRY', v_res_enq_id, 'ENQUIRY_CLOSED',
                             CONCAT('Closed (RESERVATION_EXPIRED) for car ', p_car_id));
    END IF;
END$$

-- Shared settlement + deletion helper for dealer and admin car removal.
-- Must be called inside a transaction AFTER locking the car row FOR UPDATE.
-- Settles overdue items first, then settles live items (ACTIVE eligibility
-- revoked, ACTIVE reservation cancelled, PENDING enquiries declined, ACCEPTED
-- enquiries closed), logs each with "listing removed", logs the car removal,
-- and deletes the car row (cascading wishlist, enquiry, and reservation rows).
CREATE PROCEDURE sp_settle_and_delete_car(
    IN p_user_id            INT UNSIGNED,
    IN p_car_id             INT UNSIGNED,
    IN p_car_action_details VARCHAR(255))
BEGIN
    DECLARE v_elig_enq_id INT UNSIGNED DEFAULT NULL;
    DECLARE v_res_id      INT UNSIGNED DEFAULT NULL;
    DECLARE v_enq_id      INT UNSIGNED;
    DECLARE v_enq_status  VARCHAR(10);
    DECLARE v_done        INT DEFAULT 0;

    DECLARE cur_enq CURSOR FOR
        SELECT id, status
          FROM enquiry
         WHERE car_id = p_car_id
           AND status IN ('PENDING','ACCEPTED')
           FOR UPDATE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    CALL sp_settle_car_overdue(p_car_id);

    -- Revoke any live ACTIVE eligibility before closing its enquiry
    SELECT id INTO v_elig_enq_id
      FROM enquiry
     WHERE car_id = p_car_id
       AND eligibility_status = 'ACTIVE'
     LIMIT 1
       FOR UPDATE;

    IF v_elig_enq_id IS NOT NULL THEN
        UPDATE enquiry
           SET eligibility_status = 'REVOKED'
         WHERE id = v_elig_enq_id;

        CALL sp_log_activity(p_user_id, 'ENQUIRY', v_elig_enq_id, 'ELIGIBILITY_REVOKED',
                             CONCAT('Eligibility revoked on car ', p_car_id, ': listing removed'));
    END IF;

    -- Cancel any live ACTIVE reservation before closing its enquiry
    SELECT id INTO v_res_id
      FROM reservation
     WHERE car_id = p_car_id
       AND status = 'ACTIVE'
     LIMIT 1
       FOR UPDATE;

    IF v_res_id IS NOT NULL THEN
        UPDATE reservation
           SET status = 'CANCELLED'
         WHERE id = v_res_id;

        CALL sp_log_activity(p_user_id, 'RESERVATION', v_res_id, 'RESERVATION_CANCELLED',
                             CONCAT('Reservation cancelled on car ', p_car_id, ': listing removed'));
    END IF;

    -- Decline PENDING enquiries and close ACCEPTED enquiries
    SET v_done = 0;
    OPEN cur_enq;
    settle_loop: LOOP
        FETCH cur_enq INTO v_enq_id, v_enq_status;
        IF v_done = 1 THEN
            LEAVE settle_loop;
        END IF;

        IF v_enq_status = 'PENDING' THEN
            UPDATE enquiry SET status = 'DECLINED' WHERE id = v_enq_id;
            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ENQUIRY_DECLINED',
                                 CONCAT('Enquiry declined on car ', p_car_id, ': listing removed'));
        ELSE
            UPDATE enquiry
               SET status       = 'CLOSED',
                   close_reason = 'CLOSED_BY_DEALER'
             WHERE id = v_enq_id;
            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ENQUIRY_CLOSED',
                                 CONCAT('Enquiry closed on car ', p_car_id, ': listing removed'));
        END IF;
    END LOOP settle_loop;
    CLOSE cur_enq;

    CALL sp_log_activity(p_user_id, 'CAR', p_car_id, 'CAR_REMOVED', p_car_action_details);
    DELETE FROM car WHERE id = p_car_id;
END$$


-- =====================================================================
--  SECTION 3: VIEW
-- =====================================================================
DELIMITER ;

-- Everything a visitor may see: AVAILABLE and RESERVED cars of ACTIVE
-- dealerships, joined with their car_configuration. Never exposes
-- private fields (reg_number) or dealership contact details (phone, email).
-- is_reserved indicates whether the car currently has an active hold.
-- interested_count is the anonymous number of active (PENDING or
-- ACCEPTED) enquiries on the car.
CREATE VIEW v_public_listing AS
SELECT c.id,
       c.configuration_id,
       cfg.year,
       fn_car_age(cfg.year)          AS age,
       c.mileage,
       c.price,
       cfg.fuel,
       cfg.transmission,
       cfg.color,
       c.status,
       (c.status = 'RESERVED')       AS is_reserved,
       c.description,
       c.image_url,
       m.id                          AS model_id,
       m.name                        AS model_name,
       m.body_type,
       mk.id                         AS make_id,
       mk.name                       AS make_name,
       d.id                          AS dealership_id,
       d.name                        AS dealership_name,
       d.city,
       d.state,
       (SELECT COUNT(*)
          FROM enquiry e
         WHERE e.car_id = c.id
           AND e.status IN ('PENDING','ACCEPTED')) AS interested_count
  FROM car c
  JOIN car_configuration cfg ON cfg.id = c.configuration_id
  JOIN model m               ON m.id   = cfg.model_id
  JOIN make mk               ON mk.id  = m.make_id
  JOIN dealership d          ON d.id   = c.dealership_id
 WHERE c.status IN ('AVAILABLE','RESERVED')
   AND d.status = 'ACTIVE';

DELIMITER $$

-- =====================================================================
--  SECTION 4: TRIGGERS
-- =====================================================================

-- Logs every price change automatically. It only writes a log row; it
-- never blocks or alters the dealer's edit. A trigger does not know which
-- app user made the change, so user_id is NULL.
CREATE TRIGGER trg_car_price_log
AFTER UPDATE ON car
FOR EACH ROW
BEGIN
    IF NOT (OLD.price <=> NEW.price) THEN
        INSERT INTO activity_log (user_id, entity, entity_id, action, details)
        VALUES (NULL, 'CAR', NEW.id, 'PRICE_CHANGE',
                CONCAT(TRIM(TRAILING '.00' FROM OLD.price), ' -> ',
                       TRIM(TRAILING '.00' FROM NEW.price)));
    END IF;
END$$

-- An offer can only be made on an OPEN request by an ACTIVE dealership.
-- (A second offer from the same dealership is stopped by the UNIQUE key.)
CREATE TRIGGER trg_offer_before_insert
BEFORE INSERT ON offer
FOR EACH ROW
BEGIN
    DECLARE v_request_status VARCHAR(10) DEFAULT NULL;

    SELECT status INTO v_request_status
      FROM sell_request
     WHERE id = NEW.request_id;

    IF v_request_status IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 52002, MESSAGE_TEXT = 'Sell request not found';
    ELSEIF v_request_status <> 'OPEN' THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 52004, MESSAGE_TEXT = 'This sell request is not open for offers';
    ELSEIF fn_dealership_is_active(NEW.dealership_id) = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 52003, MESSAGE_TEXT = 'Dealership is suspended or does not exist';
    END IF;
END$$

-- Offer status transitions:
--   PENDING  -> ACCEPTED, DECLINED, WITHDRAWN, CLOSED
--   ACCEPTED -> CONFIRMED, WITHDRAWN
--   CONFIRMED, DECLINED, WITHDRAWN, CLOSED are terminal.
CREATE TRIGGER trg_offer_before_update
BEFORE UPDATE ON offer
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status THEN
        IF OLD.status = 'PENDING' THEN
            IF NEW.status NOT IN ('ACCEPTED','DECLINED','WITHDRAWN','CLOSED') THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 52004,
                        MESSAGE_TEXT = 'Invalid status transition from pending offer';
            END IF;
        ELSEIF OLD.status = 'ACCEPTED' THEN
            IF NEW.status NOT IN ('CONFIRMED','WITHDRAWN') THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 52004,
                        MESSAGE_TEXT = 'Accepted offer can only be confirmed or withdrawn';
            END IF;
        ELSE
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 52004,
                    MESSAGE_TEXT = 'Only a pending or accepted offer can change status';
        END IF;
    END IF;
END$$


-- =====================================================================
--  SECTION 5: ACCOUNTS
-- =====================================================================

-- UC1. Register a customer. The role is hardcoded: nothing the client
-- sends can create a dealer or an admin. A duplicate email is turned
-- into a friendly conflict error by the 1062 handler.
CREATE PROCEDURE sp_register_customer(
    IN  p_email         VARCHAR(255),
    IN  p_password_hash VARCHAR(255),
    IN  p_full_name     VARCHAR(255),
    IN  p_phone         VARCHAR(255),
    OUT p_user_id       INT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR 1062
        CALL sp_raise(52004, 'This email is already registered');

    SET p_email     = TRIM(p_email);
    SET p_full_name = TRIM(p_full_name);
    SET p_phone     = TRIM(p_phone);

    IF p_email IS NULL OR p_email NOT REGEXP '^[^@ ]+@[^@ ]+\\.[^@ ]+$'
       OR CHAR_LENGTH(p_email) > 100 THEN
        CALL sp_raise(52001, 'A valid email address is required');
    ELSEIF p_password_hash IS NULL OR CHAR_LENGTH(p_password_hash) <> 64 THEN
        CALL sp_raise(52001, 'Invalid password hash');
    ELSEIF p_full_name IS NULL OR p_full_name = '' OR CHAR_LENGTH(p_full_name) > 100 THEN
        CALL sp_raise(52001, 'Full name is required (max 100 characters)');
    ELSEIF p_phone IS NULL OR p_phone NOT REGEXP '^[0-9+ -]{7,15}$' THEN
        CALL sp_raise(52001, 'Phone must be 7 to 15 digits');
    END IF;

    INSERT INTO user_account (email, password_hash, full_name, phone, role, dealership_id)
    VALUES (p_email, p_password_hash, p_full_name, p_phone, 'CUSTOMER', NULL);

    SET p_user_id = LAST_INSERT_ID();
    CALL sp_log_activity(p_user_id, 'USER', p_user_id, 'CUSTOMER_REGISTERED',
                         CONCAT('Customer registered: ', p_email));
END$$

-- Any logged-in user changes their own password. The current password
-- must match, and the new one must be different.
CREATE PROCEDURE sp_change_password(
    IN p_user_id  INT UNSIGNED,
    IN p_old_hash VARCHAR(255),
    IN p_new_hash VARCHAR(255))
BEGIN
    DECLARE v_current CHAR(64) DEFAULT NULL;

    -- Both hashes are required. (A NULL current password would make the
    -- comparison below NULL, i.e. "not false", and skip the check.)
    IF p_old_hash IS NULL OR CHAR_LENGTH(p_old_hash) <> 64
       OR p_new_hash IS NULL OR CHAR_LENGTH(p_new_hash) <> 64 THEN
        CALL sp_raise(52001, 'The current and the new password are required');
    ELSEIF p_old_hash = p_new_hash THEN
        CALL sp_raise(52001, 'The new password must be different from the current one');
    END IF;

    SELECT password_hash INTO v_current FROM user_account WHERE id = p_user_id;

    IF v_current IS NULL THEN
        CALL sp_raise(52002, 'User not found');
    ELSEIF NOT (v_current <=> p_old_hash) THEN
        CALL sp_raise(52003, 'Current password is incorrect');
    END IF;

    UPDATE user_account SET password_hash = p_new_hash WHERE id = p_user_id;
    CALL sp_log_activity(p_user_id, 'USER', p_user_id, 'PASSWORD_CHANGED', 'Password changed');
END$$


-- =====================================================================
--  SECTION 6: CARS, SEARCH AND WISHLIST
-- =====================================================================

-- UC2. A dealer lists a car. The caller must be a dealer of an ACTIVE
-- dealership; the details go through the shared validation chain, and the
-- system resolves or creates the matching car_configuration row.
CREATE PROCEDURE sp_add_car(
    IN  p_user_id      INT UNSIGNED,
    IN  p_reg_number   VARCHAR(255),
    IN  p_model_id     INT UNSIGNED,
    IN  p_year         INT,
    IN  p_mileage      INT,
    IN  p_price        DECIMAL(12,2),
    IN  p_fuel         VARCHAR(255),
    IN  p_transmission VARCHAR(255),
    IN  p_color        VARCHAR(255),
    IN  p_description  TEXT,
    IN  p_image_url    VARCHAR(2000),
    OUT p_car_id       INT UNSIGNED)
BEGIN
    DECLARE v_dealership INT UNSIGNED;
    DECLARE v_config_id  INT UNSIGNED;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        CALL sp_raise(52004, 'A car with this registration number already exists');
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SET p_reg_number = UPPER(TRIM(p_reg_number));
    IF p_reg_number IS NULL OR p_reg_number = '' OR CHAR_LENGTH(p_reg_number) > 12 THEN
        CALL sp_raise(52001, 'Registration number is required (max 12 characters)');
    END IF;
    IF p_image_url IS NOT NULL AND CHAR_LENGTH(p_image_url) > 255 THEN
        CALL sp_raise(52001, 'Image URL is too long');
    END IF;

    CALL sp_validate_car_details(p_model_id, p_year, p_mileage, p_price,
                                 p_fuel, p_transmission, p_color);

    START TRANSACTION;

    CALL sp_resolve_car_configuration(p_model_id, p_year, p_fuel,
                                      p_transmission, p_color, v_config_id);

    INSERT INTO car (reg_number, dealership_id, configuration_id, mileage, price,
                     status, description, image_url)
    VALUES (p_reg_number, v_dealership, v_config_id, p_mileage, p_price,
            'AVAILABLE', NULLIF(TRIM(p_description), ''), NULLIF(TRIM(p_image_url), ''));

    SET p_car_id = LAST_INSERT_ID();
    CALL sp_log_activity(p_user_id, 'CAR', p_car_id, 'CAR_ADDED',
                         CONCAT(p_reg_number, ' listed at ', TRIM(TRAILING '.00' FROM p_price)));
    COMMIT;
END$$

-- A dealer edits one of their own unsold cars (the registration number
-- and status are not editable here). Changing any grouping specification
-- moves the car to the matching configuration; price/mileage changes
-- leave the configuration association unchanged. The price trigger logs
-- any price change automatically.
CREATE PROCEDURE sp_update_car(
    IN p_user_id      INT UNSIGNED,
    IN p_car_id       INT UNSIGNED,
    IN p_model_id     INT UNSIGNED,
    IN p_year         INT,
    IN p_mileage      INT,
    IN p_price        DECIMAL(12,2),
    IN p_fuel         VARCHAR(255),
    IN p_transmission VARCHAR(255),
    IN p_color        VARCHAR(255),
    IN p_description  TEXT,
    IN p_image_url    VARCHAR(2000))
BEGIN
    DECLARE v_dealership INT UNSIGNED;
    DECLARE v_car_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_status VARCHAR(10)  DEFAULT NULL;
    DECLARE v_config_id  INT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    IF p_image_url IS NOT NULL AND CHAR_LENGTH(p_image_url) > 255 THEN
        CALL sp_raise(52001, 'Image URL is too long');
    END IF;

    CALL sp_validate_car_details(p_model_id, p_year, p_mileage, p_price,
                                 p_fuel, p_transmission, p_color);

    START TRANSACTION;

    SELECT dealership_id, status INTO v_car_dealer, v_car_status
      FROM car WHERE id = p_car_id FOR UPDATE;

    IF v_car_dealer IS NULL THEN
        CALL sp_raise(52002, 'Car not found');
    ELSEIF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'You can only edit your own dealership''s cars');
    ELSEIF v_car_status = 'SOLD' THEN
        CALL sp_raise(52004, 'Sold cars cannot be edited');
    END IF;

    CALL sp_resolve_car_configuration(p_model_id, p_year, p_fuel,
                                      p_transmission, p_color, v_config_id);

    UPDATE car
       SET configuration_id = v_config_id,
           mileage          = p_mileage,
           price            = p_price,
           description      = NULLIF(TRIM(p_description), ''),
           image_url        = NULLIF(TRIM(p_image_url), '')
     WHERE id = p_car_id;

    CALL sp_log_activity(p_user_id, 'CAR', p_car_id, 'CAR_UPDATED', 'Listing details updated');
    COMMIT;
END$$

-- A dealer removes one of their own AVAILABLE or RESERVED cars (for
-- example after an offline/walk-in sale). SOLD cars cannot be removed
-- by a dealership. All live enquiries, eligibility and reservations on
-- the car are settled and logged with "listing removed" before deletion.
CREATE PROCEDURE sp_dealer_remove_car(
    IN p_user_id INT UNSIGNED,
    IN p_car_id  INT UNSIGNED)
BEGIN
    DECLARE v_dealership INT UNSIGNED;
    DECLARE v_car_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_status VARCHAR(10)  DEFAULT NULL;
    DECLARE v_reg        VARCHAR(12)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    START TRANSACTION;

    SELECT dealership_id, status, reg_number
      INTO v_car_dealer, v_car_status, v_reg
      FROM car WHERE id = p_car_id FOR UPDATE;

    IF v_car_dealer IS NULL THEN
        CALL sp_raise(52002, 'Car not found');
    ELSEIF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'You can only remove your own dealership''s cars');
    ELSEIF v_car_status = 'SOLD' THEN
        CALL sp_raise(52004, 'Sold cars cannot be removed by a dealership');
    END IF;

    CALL sp_settle_and_delete_car(
        p_user_id, p_car_id,
        CONCAT(v_reg, ' removed by dealer: listing removed'));

    COMMIT;
END$$

-- UC3. Two-level grouped browse search over v_public_listing.
-- Applies car-level filters (price, mileage, city, keyword) to eligible
-- public cars BEFORE grouping by configuration_id, and applies
-- configuration-level filters (make, model, body_type, year, fuel,
-- transmission, color). Each grouped card reports configuration_id,
-- shared specifications, car_count, dealership_count, min_price
-- (starting price), and a random non-NULL representative image_url from
-- matching cars in that group (NULL if none have an image).
-- p_total returns the matching configuration count for pagination.
--   p_sort: price_asc (default), price_desc, year_desc, year_asc, count_desc
CREATE PROCEDURE sp_search_cars(
    IN  p_make_id      INT UNSIGNED,
    IN  p_model_id     INT UNSIGNED,
    IN  p_body_type    VARCHAR(255),
    IN  p_min_price    DECIMAL(12,2),
    IN  p_max_price    DECIMAL(12,2),
    IN  p_min_year     INT,
    IN  p_max_year     INT,
    IN  p_max_mileage  INT,
    IN  p_fuel         VARCHAR(255),
    IN  p_transmission VARCHAR(255),
    IN  p_color        VARCHAR(255),
    IN  p_city         VARCHAR(255),
    IN  p_keyword      VARCHAR(255),
    IN  p_sort         VARCHAR(255),
    IN  p_page         INT,
    IN  p_page_size    INT,
    OUT p_total        INT)
BEGIN
    DECLARE v_offset INT;

    -- Treat empty strings like "no filter".
    SET p_body_type    = NULLIF(TRIM(p_body_type), '');
    SET p_fuel         = NULLIF(TRIM(p_fuel), '');
    SET p_transmission = NULLIF(TRIM(p_transmission), '');
    SET p_color        = NULLIF(TRIM(p_color), '');
    SET p_city         = NULLIF(TRIM(p_city), '');
    SET p_keyword      = NULLIF(TRIM(p_keyword), '');
    SET p_sort         = COALESCE(NULLIF(TRIM(p_sort), ''), 'price_asc');

    IF p_sort NOT IN ('price_asc','price_desc','year_desc','year_asc','count_desc') THEN
        CALL sp_raise(52001, 'Unknown sort option');
    ELSEIF p_min_price IS NOT NULL AND p_max_price IS NOT NULL AND p_min_price > p_max_price THEN
        CALL sp_raise(52001, 'Minimum price cannot exceed maximum price');
    ELSEIF p_min_year IS NOT NULL AND p_max_year IS NOT NULL AND p_min_year > p_max_year THEN
        CALL sp_raise(52001, 'Minimum year cannot exceed maximum year');
    END IF;

    IF p_page IS NULL OR p_page < 1 THEN
        SET p_page = 1;
    END IF;
    IF p_page_size IS NULL OR p_page_size < 1 THEN
        SET p_page_size = 12;
    ELSEIF p_page_size > 50 THEN
        SET p_page_size = 50;
    END IF;
    SET v_offset = (p_page - 1) * p_page_size;

    SELECT COUNT(DISTINCT v.configuration_id)
      INTO p_total
      FROM v_public_listing v
     WHERE (p_make_id      IS NULL OR v.make_id      = p_make_id)
       AND (p_model_id     IS NULL OR v.model_id     = p_model_id)
       AND (p_body_type    IS NULL OR v.body_type    = p_body_type)
       AND (p_min_price    IS NULL OR v.price       >= p_min_price)
       AND (p_max_price    IS NULL OR v.price       <= p_max_price)
       AND (p_min_year     IS NULL OR v.year        >= p_min_year)
       AND (p_max_year     IS NULL OR v.year        <= p_max_year)
       AND (p_max_mileage  IS NULL OR v.mileage     <= p_max_mileage)
       AND (p_fuel         IS NULL OR v.fuel         = p_fuel)
       AND (p_transmission IS NULL OR v.transmission = p_transmission)
       AND (p_color        IS NULL OR v.color        = p_color)
       AND (p_city         IS NULL OR v.city         = p_city)
       AND (p_keyword      IS NULL
            OR CONCAT_WS(' ', v.make_name, v.model_name, v.color, v.description)
               LIKE CONCAT('%', p_keyword, '%'));

    SELECT v.configuration_id,
           v.make_id,
           v.make_name,
           v.model_id,
           v.model_name,
           v.body_type,
           v.year,
           v.age,
           v.fuel,
           v.transmission,
           v.color,
           COUNT(*)                        AS car_count,
           COUNT(DISTINCT v.dealership_id) AS dealership_count,
           MIN(v.price)                    AS min_price,
           (SELECT v2.image_url
              FROM v_public_listing v2
             WHERE v2.configuration_id = v.configuration_id
               AND v2.image_url IS NOT NULL
               AND (p_min_price   IS NULL OR v2.price   >= p_min_price)
               AND (p_max_price   IS NULL OR v2.price   <= p_max_price)
               AND (p_max_mileage IS NULL OR v2.mileage <= p_max_mileage)
               AND (p_city        IS NULL OR v2.city     = p_city)
               AND (p_keyword     IS NULL
                    OR CONCAT_WS(' ', v2.make_name, v2.model_name, v2.color, v2.description)
                       LIKE CONCAT('%', p_keyword, '%'))
             ORDER BY RAND()
             LIMIT 1)                      AS image_url
      FROM v_public_listing v
     WHERE (p_make_id      IS NULL OR v.make_id      = p_make_id)
       AND (p_model_id     IS NULL OR v.model_id     = p_model_id)
       AND (p_body_type    IS NULL OR v.body_type    = p_body_type)
       AND (p_min_price    IS NULL OR v.price       >= p_min_price)
       AND (p_max_price    IS NULL OR v.price       <= p_max_price)
       AND (p_min_year     IS NULL OR v.year        >= p_min_year)
       AND (p_max_year     IS NULL OR v.year        <= p_max_year)
       AND (p_max_mileage  IS NULL OR v.mileage     <= p_max_mileage)
       AND (p_fuel         IS NULL OR v.fuel         = p_fuel)
       AND (p_transmission IS NULL OR v.transmission = p_transmission)
       AND (p_color        IS NULL OR v.color        = p_color)
       AND (p_city         IS NULL OR v.city         = p_city)
       AND (p_keyword      IS NULL
            OR CONCAT_WS(' ', v.make_name, v.model_name, v.color, v.description)
               LIKE CONCAT('%', p_keyword, '%'))
     GROUP BY v.configuration_id,
              v.make_id,
              v.make_name,
              v.model_id,
              v.model_name,
              v.body_type,
              v.year,
              v.age,
              v.fuel,
              v.transmission,
              v.color
     ORDER BY
           CASE WHEN p_sort = 'price_asc'  THEN MIN(v.price) END ASC,
           CASE WHEN p_sort = 'price_desc' THEN MIN(v.price) END DESC,
           CASE WHEN p_sort = 'year_desc'  THEN v.year       END DESC,
           CASE WHEN p_sort = 'year_asc'   THEN v.year       END ASC,
           CASE WHEN p_sort = 'count_desc' THEN COUNT(*)     END DESC,
           MIN(v.price) ASC,
           v.configuration_id DESC
     LIMIT p_page_size OFFSET v_offset;
END$$

-- Expanded individual cars for a grouped card. Retains the same car-level
-- filter context (price, mileage, city, keyword) as sp_search_cars so the
-- returned cars match the grouped summary counts and starting price.
-- Excludes reg_number via v_public_listing and sorts lowest price first.
CREATE PROCEDURE sp_get_configuration_cars(
    IN p_configuration_id INT UNSIGNED,
    IN p_min_price        DECIMAL(12,2),
    IN p_max_price        DECIMAL(12,2),
    IN p_max_mileage      INT,
    IN p_city             VARCHAR(255),
    IN p_keyword          VARCHAR(255),
    IN p_customer_id      INT UNSIGNED)
BEGIN
    SET p_city    = NULLIF(TRIM(p_city), '');
    SET p_keyword = NULLIF(TRIM(p_keyword), '');

    IF p_min_price IS NOT NULL AND p_max_price IS NOT NULL AND p_min_price > p_max_price THEN
        CALL sp_raise(52001, 'Minimum price cannot exceed maximum price');
    ELSEIF NOT EXISTS (SELECT 1 FROM car_configuration WHERE id = p_configuration_id) THEN
        CALL sp_raise(52002, 'Car configuration not found');
    END IF;

    SELECT v.*,
           EXISTS (SELECT 1
                     FROM wishlist w
                    WHERE w.customer_id = p_customer_id
                      AND w.car_id = v.id) AS in_wishlist,
           EXISTS (SELECT 1
                     FROM enquiry e
                    WHERE e.customer_id = p_customer_id
                      AND e.car_id = v.id
                      AND e.status IN ('PENDING','ACCEPTED')) AS has_active_enquiry
      FROM v_public_listing
       AS v
     WHERE configuration_id = p_configuration_id
       AND (p_min_price   IS NULL OR price   >= p_min_price)
       AND (p_max_price   IS NULL OR price   <= p_max_price)
       AND (p_max_mileage IS NULL OR mileage <= p_max_mileage)
       AND (p_city        IS NULL OR city     = p_city)
       AND (p_keyword     IS NULL
            OR CONCAT_WS(' ', make_name, model_name, color, description)
               LIKE CONCAT('%', p_keyword, '%'))
     ORDER BY price ASC, mileage ASC, id ASC;
END$$

-- A customer adds or removes a car on their wishlist (a toggle).
-- Removing is always allowed. Adding needs a publicly listed car.
-- p_in_wishlist tells the caller the new state: 1 = now on the wishlist.
CREATE PROCEDURE sp_toggle_wishlist(
    IN  p_user_id     INT UNSIGNED,
    IN  p_car_id      INT UNSIGNED,
    OUT p_in_wishlist TINYINT)
BEGIN
    CALL sp_require_role(p_user_id, 'CUSTOMER');

    IF EXISTS (SELECT 1 FROM wishlist
                WHERE customer_id = p_user_id AND car_id = p_car_id) THEN
        DELETE FROM wishlist WHERE customer_id = p_user_id AND car_id = p_car_id;
        SET p_in_wishlist = 0;
    ELSE
        IF NOT EXISTS (SELECT 1 FROM car WHERE id = p_car_id) THEN
            CALL sp_raise(52002, 'Car not found');
        ELSEIF NOT EXISTS (SELECT 1 FROM v_public_listing WHERE id = p_car_id) THEN
            CALL sp_raise(52003, 'This car is no longer publicly listed');
        END IF;

        INSERT INTO wishlist (customer_id, car_id) VALUES (p_user_id, p_car_id);
        SET p_in_wishlist = 1;
    END IF;
END$$


-- =====================================================================
--  SECTION 7: SELLING A CAR TO DEALERSHIPS (sell requests and offers)
-- =====================================================================

-- UC6. A customer posts a request to sell their car.
CREATE PROCEDURE sp_post_sell_request(
    IN  p_user_id      INT UNSIGNED,
    IN  p_model_id     INT UNSIGNED,
    IN  p_reg_number   VARCHAR(255),
    IN  p_year         INT,
    IN  p_mileage      INT,
    IN  p_fuel         VARCHAR(255),
    IN  p_transmission VARCHAR(255),
    IN  p_color        VARCHAR(255),
    IN  p_asking_price DECIMAL(12,2),
    OUT p_request_id   INT UNSIGNED)
BEGIN
    CALL sp_require_role(p_user_id, 'CUSTOMER');

    SET p_reg_number = UPPER(TRIM(p_reg_number));
    IF p_reg_number IS NULL OR p_reg_number = '' OR CHAR_LENGTH(p_reg_number) > 12 THEN
        CALL sp_raise(52001, 'Registration number is required (max 12 characters)');
    END IF;

    CALL sp_validate_car_details(p_model_id, p_year, p_mileage, p_asking_price,
                                 p_fuel, p_transmission, p_color);

    IF EXISTS (SELECT 1 FROM car WHERE reg_number = p_reg_number) THEN
        CALL sp_raise(52004, 'A car with this registration number is already on AutoHub');
    ELSEIF EXISTS (SELECT 1 FROM sell_request
                    WHERE reg_number = p_reg_number AND status = 'OPEN') THEN
        CALL sp_raise(52004, 'There is already an open sell request for this registration number');
    END IF;

    INSERT INTO sell_request (customer_id, model_id, reg_number, year, mileage,
                              fuel, transmission, color, asking_price)
    VALUES (p_user_id, p_model_id, p_reg_number, p_year, p_mileage,
            p_fuel, p_transmission, TRIM(p_color), p_asking_price);

    SET p_request_id = LAST_INSERT_ID();
    CALL sp_log_activity(p_user_id, 'SELL_REQUEST', p_request_id, 'SELL_REQUEST_POSTED',
                         CONCAT(p_reg_number, ' asking ', TRIM(TRAILING '.00' FROM p_asking_price)));
END$$

-- A customer cancels their own OPEN request; any accepted offer is
-- withdrawn and pending offers are declined. One transaction, so there
-- is never a cancelled request with live offers.
CREATE PROCEDURE sp_cancel_sell_request(
    IN p_user_id    INT UNSIGNED,
    IN p_request_id INT UNSIGNED)
BEGIN
    DECLARE v_customer INT UNSIGNED DEFAULT NULL;
    DECLARE v_status   VARCHAR(10)  DEFAULT NULL;
    DECLARE v_declined INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'CUSTOMER');

    START TRANSACTION;

    SELECT customer_id, status INTO v_customer, v_status
      FROM sell_request WHERE id = p_request_id FOR UPDATE;

    IF v_customer IS NULL THEN
        CALL sp_raise(52002, 'Sell request not found');
    ELSEIF v_customer <> p_user_id THEN
        CALL sp_raise(52003, 'This is not your sell request');
    ELSEIF v_status <> 'OPEN' THEN
        CALL sp_raise(52004, 'Only open requests can be cancelled');
    END IF;

    UPDATE sell_request SET status = 'CANCELLED' WHERE id = p_request_id;
    UPDATE offer SET status = 'WITHDRAWN'
     WHERE request_id = p_request_id AND status = 'ACCEPTED';
    UPDATE offer SET status = 'DECLINED'
     WHERE request_id = p_request_id AND status = 'PENDING';
    SET v_declined = ROW_COUNT();

    CALL sp_log_activity(p_user_id, 'SELL_REQUEST', p_request_id, 'SELL_REQUEST_CANCELLED',
                         CONCAT('Cancelled by customer; ', v_declined, ' pending offers declined'));
    COMMIT;
END$$

-- UC7. A dealership offers to buy a customer's car. It states what it
-- will pay (amount) and the price it will list the car at once the
-- sale is confirmed (listing_price). The BEFORE INSERT trigger checks the
-- request is open; the UNIQUE key allows one offer per dealership per
-- request (a withdrawn offer still counts, so it cannot be repeated).
CREATE PROCEDURE sp_submit_offer(
    IN  p_user_id       INT UNSIGNED,
    IN  p_request_id    INT UNSIGNED,
    IN  p_amount        DECIMAL(12,2),
    IN  p_listing_price DECIMAL(12,2),
    IN  p_message       VARCHAR(2000),
    OUT p_offer_id      INT UNSIGNED)
BEGIN
    DECLARE v_dealership INT UNSIGNED;

    DECLARE EXIT HANDLER FOR 1062
        CALL sp_raise(52004, 'Your dealership has already made an offer on this request');

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    IF p_amount IS NULL OR p_amount <= 0 THEN
        CALL sp_raise(52001, 'Offer amount must be greater than 0');
    ELSEIF p_listing_price IS NULL OR p_listing_price <= 0 THEN
        CALL sp_raise(52001, 'Listing price must be greater than 0');
    ELSEIF p_message IS NOT NULL AND CHAR_LENGTH(p_message) > 500 THEN
        CALL sp_raise(52001, 'Message is too long (max 500 characters)');
    END IF;

    INSERT INTO offer (request_id, dealership_id, amount, listing_price, message)
    VALUES (p_request_id, v_dealership, p_amount, p_listing_price,
            NULLIF(TRIM(p_message), ''));

    SET p_offer_id = LAST_INSERT_ID();
    CALL sp_log_activity(p_user_id, 'OFFER', p_offer_id, 'OFFER_SUBMITTED',
                         CONCAT('Offer ', TRIM(TRAILING '.00' FROM p_amount),
                                ' on request ', p_request_id));
END$$

-- A dealer withdraws their own PENDING or ACCEPTED offer (backing out
-- before sale confirmation). The request stays OPEN and other pending
-- offers stay PENDING.
CREATE PROCEDURE sp_withdraw_offer(
    IN p_user_id  INT UNSIGNED,
    IN p_offer_id INT UNSIGNED)
BEGIN
    DECLARE v_dealership   INT UNSIGNED;
    DECLARE v_request_id   INT UNSIGNED DEFAULT NULL;
    DECLARE v_req_status   VARCHAR(10)  DEFAULT NULL;
    DECLARE v_offer_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_status       VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT request_id INTO v_request_id FROM offer WHERE id = p_offer_id;
    IF v_request_id IS NULL THEN
        CALL sp_raise(52002, 'Offer not found');
    END IF;

    START TRANSACTION;

    SELECT status INTO v_req_status
      FROM sell_request WHERE id = v_request_id FOR UPDATE;

    SELECT dealership_id, status INTO v_offer_dealer, v_status
      FROM offer WHERE id = p_offer_id FOR UPDATE;

    IF v_offer_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This is not your dealership''s offer');
    ELSEIF v_req_status <> 'OPEN' THEN
        CALL sp_raise(52004, 'This sell request is already closed');
    ELSEIF v_status NOT IN ('PENDING','ACCEPTED') THEN
        CALL sp_raise(52004, 'Only pending or accepted offers can be withdrawn');
    END IF;

    UPDATE offer SET status = 'WITHDRAWN' WHERE id = p_offer_id;

    CALL sp_log_activity(p_user_id, 'OFFER', p_offer_id, 'OFFER_WITHDRAWN',
                         CASE WHEN v_status = 'ACCEPTED'
                              THEN CONCAT('Accepted offer withdrawn by dealer on request ', v_request_id)
                              ELSE 'Offer withdrawn by dealer' END);
    COMMIT;
END$$

-- UC8 (Step 3). A customer accepts one pending offer.
-- Only marks that offer as ACCEPTED; other offers stay PENDING and the
-- sell request stays OPEN. Only one active acceptance is allowed at a
-- time (enforced via FOR UPDATE check and uq_offer_one_accepted).
CREATE PROCEDURE sp_accept_offer(
    IN p_user_id  INT UNSIGNED,
    IN p_offer_id INT UNSIGNED)
BEGIN
    DECLARE v_request_id   INT UNSIGNED DEFAULT NULL;
    DECLARE v_offer_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_offer_status VARCHAR(10)  DEFAULT NULL;
    DECLARE v_req_customer INT UNSIGNED DEFAULT NULL;
    DECLARE v_req_status   VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        CALL sp_raise(52004, 'Another offer is already accepted and awaiting dealer confirmation');
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'CUSTOMER');

    SELECT request_id INTO v_request_id FROM offer WHERE id = p_offer_id;
    IF v_request_id IS NULL THEN
        CALL sp_raise(52002, 'Offer not found');
    END IF;

    START TRANSACTION;

    SELECT customer_id, status
      INTO v_req_customer, v_req_status
      FROM sell_request WHERE id = v_request_id FOR UPDATE;

    SELECT dealership_id, status
      INTO v_offer_dealer, v_offer_status
      FROM offer WHERE id = p_offer_id FOR UPDATE;

    IF v_req_customer <> p_user_id THEN
        CALL sp_raise(52003, 'This is not your sell request');
    ELSEIF v_req_status <> 'OPEN' THEN
        CALL sp_raise(52004, 'This sell request is already closed');
    ELSEIF v_offer_status <> 'PENDING' THEN
        CALL sp_raise(52004, 'This offer is no longer pending');
    ELSEIF fn_dealership_is_active(v_offer_dealer) = 0 THEN
        CALL sp_raise(52004, 'This dealership is currently suspended');
    ELSEIF EXISTS (SELECT 1 FROM offer
                    WHERE request_id = v_request_id AND status = 'ACCEPTED') THEN
        CALL sp_raise(52004, 'Another offer is already accepted and awaiting dealer confirmation');
    END IF;

    UPDATE offer SET status = 'ACCEPTED' WHERE id = p_offer_id;

    CALL sp_log_activity(p_user_id, 'OFFER', p_offer_id, 'OFFER_ACCEPTED',
                         CONCAT('Request ', v_request_id, ' accepted offer ', p_offer_id,
                                '; awaiting dealer confirmation'));
    COMMIT;
END$$

-- Customer backs out of an active acceptance before the dealer confirms.
-- Marks the accepted offer WITHDRAWN; the request stays OPEN and other
-- pending offers remain available for the customer to accept.
CREATE PROCEDURE sp_cancel_offer_acceptance(
    IN p_user_id  INT UNSIGNED,
    IN p_offer_id INT UNSIGNED)
BEGIN
    DECLARE v_request_id   INT UNSIGNED DEFAULT NULL;
    DECLARE v_req_customer INT UNSIGNED DEFAULT NULL;
    DECLARE v_req_status   VARCHAR(10)  DEFAULT NULL;
    DECLARE v_offer_status VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'CUSTOMER');

    SELECT request_id INTO v_request_id FROM offer WHERE id = p_offer_id;
    IF v_request_id IS NULL THEN
        CALL sp_raise(52002, 'Offer not found');
    END IF;

    START TRANSACTION;

    SELECT customer_id, status
      INTO v_req_customer, v_req_status
      FROM sell_request WHERE id = v_request_id FOR UPDATE;

    SELECT status
      INTO v_offer_status
      FROM offer WHERE id = p_offer_id FOR UPDATE;

    IF v_req_customer <> p_user_id THEN
        CALL sp_raise(52003, 'This is not your sell request');
    ELSEIF v_req_status <> 'OPEN' THEN
        CALL sp_raise(52004, 'This sell request is already closed');
    ELSEIF v_offer_status <> 'ACCEPTED' THEN
        CALL sp_raise(52004, 'Only an accepted offer can have its acceptance cancelled');
    END IF;

    UPDATE offer SET status = 'WITHDRAWN' WHERE id = p_offer_id;

    CALL sp_log_activity(p_user_id, 'OFFER', p_offer_id, 'OFFER_WITHDRAWN',
                         CONCAT('Acceptance cancelled by customer on request ', v_request_id));
    COMMIT;
END$$

-- Step 5. The accepted dealer confirms the sale. ONE transaction:
--   * mark the accepted offer CONFIRMED
--   * close all other pending offers on the request (CLOSED)
--   * close the sell request as COMPLETED
--   * add the car to the confirming dealership's inventory (AVAILABLE)
CREATE PROCEDURE sp_confirm_offer(
    IN  p_user_id  INT UNSIGNED,
    IN  p_offer_id INT UNSIGNED,
    OUT p_car_id   INT UNSIGNED)
BEGIN
    DECLARE v_dealership    INT UNSIGNED;
    DECLARE v_request_id    INT UNSIGNED DEFAULT NULL;
    DECLARE v_offer_dealer  INT UNSIGNED DEFAULT NULL;
    DECLARE v_offer_status  VARCHAR(10)  DEFAULT NULL;
    DECLARE v_listing_price DECIMAL(12,2);
    DECLARE v_req_status    VARCHAR(10)  DEFAULT NULL;
    DECLARE v_model         INT UNSIGNED;
    DECLARE v_reg           VARCHAR(12);
    DECLARE v_year          INT;
    DECLARE v_mileage       INT;
    DECLARE v_fuel          VARCHAR(10);
    DECLARE v_transmission  VARCHAR(10);
    DECLARE v_color         VARCHAR(30);
    DECLARE v_config_id     INT UNSIGNED;
    DECLARE v_other_id      INT UNSIGNED;
    DECLARE v_closed        INT DEFAULT 0;
    DECLARE v_done          INT DEFAULT 0;

    DECLARE cur_other CURSOR FOR
        SELECT id FROM offer
         WHERE request_id = v_request_id
           AND id <> p_offer_id
           AND status = 'PENDING'
           FOR UPDATE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        CALL sp_raise(52004, 'A car with this registration number already exists on AutoHub');
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT request_id INTO v_request_id FROM offer WHERE id = p_offer_id;
    IF v_request_id IS NULL THEN
        CALL sp_raise(52002, 'Offer not found');
    END IF;

    START TRANSACTION;

    SELECT status, model_id, reg_number, year, mileage,
           fuel, transmission, color
      INTO v_req_status, v_model, v_reg, v_year, v_mileage,
           v_fuel, v_transmission, v_color
      FROM sell_request WHERE id = v_request_id FOR UPDATE;

    SELECT dealership_id, status, listing_price
      INTO v_offer_dealer, v_offer_status, v_listing_price
      FROM offer WHERE id = p_offer_id FOR UPDATE;

    IF v_offer_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This is not your dealership''s offer');
    ELSEIF v_req_status <> 'OPEN' THEN
        CALL sp_raise(52004, 'This sell request is already closed');
    ELSEIF v_offer_status <> 'ACCEPTED' THEN
        CALL sp_raise(52004, 'Only an accepted offer can be confirmed');
    ELSEIF EXISTS (SELECT 1 FROM car WHERE reg_number = v_reg) THEN
        CALL sp_raise(52004, 'A car with this registration number already exists on AutoHub');
    END IF;

    UPDATE offer SET status = 'CONFIRMED' WHERE id = p_offer_id;

    SET v_done = 0;
    OPEN cur_other;
    close_loop: LOOP
        FETCH cur_other INTO v_other_id;
        IF v_done = 1 THEN
            LEAVE close_loop;
        END IF;

        UPDATE offer SET status = 'CLOSED' WHERE id = v_other_id;
        CALL sp_log_activity(p_user_id, 'OFFER', v_other_id, 'OFFER_CLOSED',
                             CONCAT('Closed automatically: offer ', p_offer_id, ' was confirmed'));
        SET v_closed = v_closed + 1;
    END LOOP close_loop;
    CLOSE cur_other;

    UPDATE sell_request SET status = 'COMPLETED' WHERE id = v_request_id;

    CALL sp_resolve_car_configuration(v_model, v_year, v_fuel,
                                      v_transmission, v_color, v_config_id);

    INSERT INTO car (reg_number, dealership_id, configuration_id, mileage, price,
                     status, description)
    VALUES (v_reg, v_dealership, v_config_id, v_mileage, v_listing_price,
            'AVAILABLE', 'Acquired through AutoHub sell request.');
    SET p_car_id = LAST_INSERT_ID();

    CALL sp_log_activity(p_user_id, 'OFFER', p_offer_id, 'OFFER_CONFIRMED',
                         CONCAT('Request ', v_request_id, ' confirmed offer ', p_offer_id, '; ',
                                v_closed, ' others closed'));
    CALL sp_log_activity(p_user_id, 'SELL_REQUEST', v_request_id, 'SELL_REQUEST_COMPLETED',
                         CONCAT('Completed with offer ', p_offer_id));
    CALL sp_log_activity(p_user_id, 'CAR', p_car_id, 'CAR_ADDED',
                         CONCAT(v_reg, ' acquired and listed at ',
                                TRIM(TRAILING '.00' FROM v_listing_price)));
    COMMIT;
END$$

-- UC11. Expire OPEN requests older than p_days days, withdraw any
-- accepted offer on them, and decline their pending offers. A WHILE loop
-- picks the oldest expired request each pass until none are left.
-- Returns how many were expired.
CREATE PROCEDURE sp_expire_old_requests(
    IN  p_user_id       INT UNSIGNED,
    IN  p_days          INT,
    OUT p_expired_count INT)
BEGIN
    DECLARE v_request_id INT UNSIGNED DEFAULT NULL;
    DECLARE v_declined   INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'ADMIN');
    IF p_days IS NULL OR p_days < 1 THEN
        CALL sp_raise(52001, 'Number of days must be at least 1');
    END IF;

    SET p_expired_count = 0;
    START TRANSACTION;

    SELECT id INTO v_request_id
      FROM sell_request
     WHERE status = 'OPEN' AND created_at < NOW() - INTERVAL p_days DAY
     ORDER BY created_at
     LIMIT 1
       FOR UPDATE;

    WHILE v_request_id IS NOT NULL DO
        UPDATE sell_request SET status = 'EXPIRED' WHERE id = v_request_id;
        UPDATE offer SET status = 'WITHDRAWN'
         WHERE request_id = v_request_id AND status = 'ACCEPTED';
        UPDATE offer SET status = 'DECLINED'
         WHERE request_id = v_request_id AND status = 'PENDING';
        SET v_declined = ROW_COUNT();

        CALL sp_log_activity(p_user_id, 'SELL_REQUEST', v_request_id, 'SELL_REQUEST_EXPIRED',
                             CONCAT('Expired after ', p_days, ' days; ',
                                    v_declined, ' pending offers declined'));
        SET p_expired_count = p_expired_count + 1;

        SET v_request_id = NULL;
        SELECT id INTO v_request_id
          FROM sell_request
         WHERE status = 'OPEN' AND created_at < NOW() - INTERVAL p_days DAY
         ORDER BY created_at
         LIMIT 1
           FOR UPDATE;
    END WHILE;

    COMMIT;
END$$


-- =====================================================================
--  SECTION 8: ENQUIRIES, ELIGIBILITY, RESERVATIONS & SALE COMPLETION
--  Three-stage buying workflow:
--    1. Enquiry (PENDING -> ACCEPTED / DECLINED / CLOSED)
--    2. Reservation eligibility (24h, folded into enquiry, 1 ACTIVE/car)
--    3. Reservation (72h exclusive hold; car becomes RESERVED)
--    4. Sale completion (RESERVED -> reservation holder; AVAILABLE ->
--       dealer picks a customer with an ACCEPTED enquiry)
-- =====================================================================

-- Customer submits an enquiry for a publicly listed car (AVAILABLE or
-- RESERVED, active dealership). A customer may have at most one active
-- (PENDING or ACCEPTED) enquiry per car.
CREATE PROCEDURE sp_submit_enquiry(
    IN  p_user_id    INT UNSIGNED,
    IN  p_car_id     INT UNSIGNED,
    IN  p_message    VARCHAR(2000),
    OUT p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_car_status    VARCHAR(10) DEFAULT NULL;
    DECLARE v_dealer_status VARCHAR(10) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        CALL sp_raise(52004, 'You already have an active enquiry for this car');
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'CUSTOMER');

    IF p_message IS NOT NULL AND CHAR_LENGTH(p_message) > 255 THEN
        CALL sp_raise(52001, 'Message is too long (max 255 characters)');
    END IF;

    START TRANSACTION;

    SELECT c.status INTO v_car_status
      FROM car c
     WHERE c.id = p_car_id
       FOR UPDATE;

    IF v_car_status IS NULL THEN
        CALL sp_raise(52002, 'Car not found');
    END IF;

    CALL sp_settle_car_overdue(p_car_id);

    SELECT c.status, d.status
      INTO v_car_status, v_dealer_status
      FROM car c
      JOIN dealership d ON d.id = c.dealership_id
     WHERE c.id = p_car_id;

    IF v_car_status NOT IN ('AVAILABLE','RESERVED') OR v_dealer_status <> 'ACTIVE' THEN
        CALL sp_raise(52004, 'This car is no longer publicly listed');
    END IF;

    INSERT INTO enquiry (car_id, customer_id, message)
    VALUES (p_car_id, p_user_id, NULLIF(TRIM(p_message), ''));

    SET p_enquiry_id = LAST_INSERT_ID();
    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ENQUIRY_SUBMITTED',
                         CONCAT('Enquiry submitted for car ', p_car_id));
    COMMIT;
END$$

-- Dealer accepts a PENDING enquiry on one of their unsold cars.
CREATE PROCEDURE sp_accept_enquiry(
    IN p_user_id    INT UNSIGNED,
    IN p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_dealership INT UNSIGNED;
    DECLARE v_car_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_status VARCHAR(10)  DEFAULT NULL;
    DECLARE v_status     VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT dealership_id, status INTO v_car_dealer, v_car_status
      FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT status INTO v_car_status FROM car WHERE id = v_car_id;
    SELECT status INTO v_status FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This enquiry is for another dealership''s car');
    ELSEIF v_car_status = 'SOLD' THEN
        CALL sp_raise(52004, 'This car is already sold');
    ELSEIF v_status <> 'PENDING' THEN
        CALL sp_raise(52004, 'Only pending enquiries can be accepted');
    END IF;

    UPDATE enquiry SET status = 'ACCEPTED' WHERE id = p_enquiry_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ENQUIRY_ACCEPTED',
                         CONCAT('Enquiry accepted for car ', v_car_id));
    COMMIT;
END$$

-- Dealer declines a PENDING enquiry on one of their cars (terminal).
CREATE PROCEDURE sp_decline_enquiry(
    IN p_user_id    INT UNSIGNED,
    IN p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_dealership INT UNSIGNED;
    DECLARE v_car_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_status     VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT dealership_id INTO v_car_dealer FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT status INTO v_status FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This enquiry is for another dealership''s car');
    ELSEIF v_status <> 'PENDING' THEN
        CALL sp_raise(52004, 'Only pending enquiries can be declined');
    END IF;

    UPDATE enquiry SET status = 'DECLINED' WHERE id = p_enquiry_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ENQUIRY_DECLINED',
                         CONCAT('Enquiry declined for car ', v_car_id));
    COMMIT;
END$$

-- Customer withdraws their own PENDING or ACCEPTED enquiry. If an
-- eligibility is ACTIVE, it is cleared. Blocked while a reservation is
-- ACTIVE (the reservation must be cancelled instead).
CREATE PROCEDURE sp_withdraw_enquiry(
    IN p_user_id    INT UNSIGNED,
    IN p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_car_id      INT UNSIGNED DEFAULT NULL;
    DECLARE v_customer_id INT UNSIGNED DEFAULT NULL;
    DECLARE v_status      VARCHAR(10)  DEFAULT NULL;
    DECLARE v_elig_status VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'CUSTOMER');

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT id INTO v_car_id FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT customer_id, status, eligibility_status
      INTO v_customer_id, v_status, v_elig_status
      FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_customer_id <> p_user_id THEN
        CALL sp_raise(52003, 'This is not your enquiry');
    ELSEIF v_status NOT IN ('PENDING','ACCEPTED') THEN
        CALL sp_raise(52004, 'Only active enquiries can be withdrawn');
    ELSEIF EXISTS (SELECT 1 FROM reservation
                    WHERE enquiry_id = p_enquiry_id AND status = 'ACTIVE') THEN
        CALL sp_raise(52004, 'Cannot withdraw an enquiry while a reservation is active; cancel the reservation instead');
    END IF;

    UPDATE enquiry
       SET status                 = 'CLOSED',
           close_reason           = 'WITHDRAWN',
           eligibility_granted_at = CASE WHEN v_elig_status = 'ACTIVE' THEN NULL ELSE eligibility_granted_at END,
           eligibility_expires_at = CASE WHEN v_elig_status = 'ACTIVE' THEN NULL ELSE eligibility_expires_at END,
           eligibility_status     = CASE WHEN v_elig_status = 'ACTIVE' THEN 'NONE' ELSE eligibility_status END
     WHERE id = p_enquiry_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ENQUIRY_WITHDRAWN',
                         CONCAT('Enquiry withdrawn by customer on car ', v_car_id));
    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ENQUIRY_CLOSED',
                         CONCAT('Closed (WITHDRAWN) on car ', v_car_id));
    COMMIT;
END$$

-- Dealer closes an ACCEPTED enquiry (close_reason: CLOSED_BY_DEALER).
-- If an eligibility is ACTIVE, it is cleared. Blocked while a reservation
-- is ACTIVE (the reservation must be cancelled instead).
CREATE PROCEDURE sp_close_enquiry(
    IN p_user_id    INT UNSIGNED,
    IN p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_dealership  INT UNSIGNED;
    DECLARE v_car_id      INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_dealer  INT UNSIGNED DEFAULT NULL;
    DECLARE v_status      VARCHAR(10)  DEFAULT NULL;
    DECLARE v_elig_status VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT dealership_id INTO v_car_dealer FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT status, eligibility_status
      INTO v_status, v_elig_status
      FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This enquiry is for another dealership''s car');
    ELSEIF v_status <> 'ACCEPTED' THEN
        CALL sp_raise(52004, 'Only accepted enquiries can be closed by the dealer');
    ELSEIF EXISTS (SELECT 1 FROM reservation
                    WHERE enquiry_id = p_enquiry_id AND status = 'ACTIVE') THEN
        CALL sp_raise(52004, 'Cannot close an enquiry while a reservation is active; cancel the reservation instead');
    END IF;

    UPDATE enquiry
       SET status                 = 'CLOSED',
           close_reason           = 'CLOSED_BY_DEALER',
           eligibility_granted_at = CASE WHEN v_elig_status = 'ACTIVE' THEN NULL ELSE eligibility_granted_at END,
           eligibility_expires_at = CASE WHEN v_elig_status = 'ACTIVE' THEN NULL ELSE eligibility_expires_at END,
           eligibility_status     = CASE WHEN v_elig_status = 'ACTIVE' THEN 'NONE' ELSE eligibility_status END
     WHERE id = p_enquiry_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ENQUIRY_CLOSED',
                         CONCAT('Closed (CLOSED_BY_DEALER) on car ', v_car_id));
    COMMIT;
END$$

-- Dealer grants 24-hour reservation eligibility to an ACCEPTED enquiry.
-- Car must be AVAILABLE (not RESERVED or SOLD). Only one customer may
-- hold ACTIVE eligibility per car at a time. Does not change car status.
CREATE PROCEDURE sp_grant_eligibility(
    IN p_user_id    INT UNSIGNED,
    IN p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_dealership  INT UNSIGNED;
    DECLARE v_car_id      INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_dealer  INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_status  VARCHAR(10)  DEFAULT NULL;
    DECLARE v_status      VARCHAR(10)  DEFAULT NULL;
    DECLARE v_elig_status VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        CALL sp_raise(52004, 'Another customer already holds active eligibility for this car');
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT dealership_id INTO v_car_dealer FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT status INTO v_car_status FROM car WHERE id = v_car_id;
    SELECT status, eligibility_status
      INTO v_status, v_elig_status
      FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This enquiry is for another dealership''s car');
    ELSEIF v_car_status = 'RESERVED' THEN
        CALL sp_raise(52004, 'Cannot grant eligibility while the car is reserved');
    ELSEIF v_car_status = 'SOLD' THEN
        CALL sp_raise(52004, 'This car is already sold');
    ELSEIF v_status <> 'ACCEPTED' THEN
        CALL sp_raise(52004, 'Eligibility can only be granted for an accepted enquiry');
    ELSEIF v_elig_status = 'ACTIVE' THEN
        CALL sp_raise(52004, 'This enquiry already has active eligibility');
    ELSEIF EXISTS (SELECT 1 FROM enquiry
                    WHERE car_id = v_car_id AND eligibility_status = 'ACTIVE') THEN
        CALL sp_raise(52004, 'Another customer already holds active eligibility for this car');
    END IF;

    UPDATE enquiry
       SET eligibility_status     = 'ACTIVE',
           eligibility_granted_at = NOW(),
           eligibility_expires_at = NOW() + INTERVAL 24 HOUR
     WHERE id = p_enquiry_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ELIGIBILITY_GRANTED',
                         CONCAT('24h eligibility granted on car ', v_car_id));
    COMMIT;
END$$

-- Dealer revokes an ACTIVE eligibility. The enquiry remains ACCEPTED so
-- the dealer can grant eligibility again to this or another customer.
CREATE PROCEDURE sp_revoke_eligibility(
    IN p_user_id    INT UNSIGNED,
    IN p_enquiry_id INT UNSIGNED)
BEGIN
    DECLARE v_dealership  INT UNSIGNED;
    DECLARE v_car_id      INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_dealer  INT UNSIGNED DEFAULT NULL;
    DECLARE v_elig_status VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT dealership_id INTO v_car_dealer FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT eligibility_status INTO v_elig_status
      FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This enquiry is for another dealership''s car');
    ELSEIF v_elig_status <> 'ACTIVE' THEN
        CALL sp_raise(52004, 'Only active eligibility can be revoked');
    END IF;

    UPDATE enquiry
       SET eligibility_status = 'REVOKED'
     WHERE id = p_enquiry_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', p_enquiry_id, 'ELIGIBILITY_REVOKED',
                         CONCAT('Eligibility revoked on car ', v_car_id));
    COMMIT;
END$$

-- Customer confirms a reservation using their ACTIVE 24h eligibility.
-- Creates an ACTIVE 72h reservation, marks eligibility USED, and sets
-- the car status to RESERVED.
CREATE PROCEDURE sp_create_reservation(
    IN  p_user_id        INT UNSIGNED,
    IN  p_enquiry_id     INT UNSIGNED,
    OUT p_reservation_id INT UNSIGNED)
BEGIN
    DECLARE v_car_id        INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_status    VARCHAR(10)  DEFAULT NULL;
    DECLARE v_dealer_status VARCHAR(10)  DEFAULT NULL;
    DECLARE v_customer_id   INT UNSIGNED DEFAULT NULL;
    DECLARE v_status        VARCHAR(10)  DEFAULT NULL;
    DECLARE v_elig_status   VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        CALL sp_raise(52004, 'This car already has an active reservation');
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'CUSTOMER');

    SELECT car_id INTO v_car_id FROM enquiry WHERE id = p_enquiry_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Enquiry not found');
    END IF;

    START TRANSACTION;

    SELECT c.status INTO v_car_status
      FROM car c WHERE c.id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT c.status, d.status
      INTO v_car_status, v_dealer_status
      FROM car c
      JOIN dealership d ON d.id = c.dealership_id
     WHERE c.id = v_car_id;

    SELECT customer_id, status, eligibility_status
      INTO v_customer_id, v_status, v_elig_status
      FROM enquiry WHERE id = p_enquiry_id FOR UPDATE;

    IF v_customer_id <> p_user_id THEN
        CALL sp_raise(52003, 'This is not your enquiry');
    ELSEIF v_dealer_status <> 'ACTIVE' THEN
        CALL sp_raise(52003, 'This dealership is currently suspended');
    ELSEIF v_car_status = 'RESERVED' THEN
        CALL sp_raise(52004, 'This car is already reserved');
    ELSEIF v_car_status = 'SOLD' THEN
        CALL sp_raise(52004, 'This car is already sold');
    ELSEIF v_status <> 'ACCEPTED' OR v_elig_status <> 'ACTIVE' THEN
        CALL sp_raise(52004, 'Active reservation eligibility is required to reserve this car');
    END IF;

    INSERT INTO reservation (enquiry_id, car_id, customer_id, status, expires_at)
    VALUES (p_enquiry_id, v_car_id, p_user_id, 'ACTIVE', NOW() + INTERVAL 72 HOUR);

    SET p_reservation_id = LAST_INSERT_ID();

    UPDATE enquiry
       SET eligibility_status = 'USED'
     WHERE id = p_enquiry_id;

    UPDATE car
       SET status = 'RESERVED'
     WHERE id = v_car_id;

    CALL sp_log_activity(p_user_id, 'RESERVATION', p_reservation_id, 'RESERVATION_CREATED',
                         CONCAT('72h reservation created on car ', v_car_id));
    COMMIT;
END$$

-- Ends an ACTIVE reservation without a sale:
--   * a CUSTOMER may cancel their own ACTIVE reservation
--   * an ACTIVE DEALER may cancel an ACTIVE reservation on their own car
-- Result: reservation CANCELLED, enquiry CLOSED (RESERVATION_CANCELLED),
-- car returns to AVAILABLE.
CREATE PROCEDURE sp_cancel_reservation(
    IN p_user_id        INT UNSIGNED,
    IN p_reservation_id INT UNSIGNED)
BEGIN
    DECLARE v_role       VARCHAR(10);
    DECLARE v_dealership INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_dealer INT UNSIGNED DEFAULT NULL;
    DECLARE v_enquiry_id INT UNSIGNED DEFAULT NULL;
    DECLARE v_customer   INT UNSIGNED DEFAULT NULL;
    DECLARE v_status     VARCHAR(10)  DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET v_role = fn_user_role(p_user_id);
    IF v_role IS NULL THEN
        CALL sp_raise(52002, 'User not found');
    ELSEIF v_role NOT IN ('CUSTOMER','DEALER') THEN
        CALL sp_raise(52003, 'Only customers and dealers can do this');
    ELSEIF v_role = 'DEALER' THEN
        SET v_dealership = fn_user_dealership_id(p_user_id);
        IF fn_dealership_is_active(v_dealership) = 0 THEN
            CALL sp_raise(52003, 'Your dealership is suspended');
        END IF;
    END IF;

    SELECT car_id INTO v_car_id FROM reservation WHERE id = p_reservation_id;
    IF v_car_id IS NULL THEN
        CALL sp_raise(52002, 'Reservation not found');
    END IF;

    START TRANSACTION;

    SELECT dealership_id INTO v_car_dealer FROM car WHERE id = v_car_id FOR UPDATE;

    CALL sp_settle_car_overdue(v_car_id);

    SELECT enquiry_id, customer_id, status
      INTO v_enquiry_id, v_customer, v_status
      FROM reservation WHERE id = p_reservation_id FOR UPDATE;

    IF v_role = 'CUSTOMER' AND v_customer <> p_user_id THEN
        CALL sp_raise(52003, 'This is not your reservation');
    ELSEIF v_role = 'DEALER' AND v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'This reservation is for another dealership''s car');
    ELSEIF v_status <> 'ACTIVE' THEN
        CALL sp_raise(52004, 'Only active reservations can be cancelled');
    END IF;

    UPDATE reservation
       SET status = 'CANCELLED'
     WHERE id = p_reservation_id;

    UPDATE enquiry
       SET status       = 'CLOSED',
           close_reason = 'RESERVATION_CANCELLED'
     WHERE id = v_enquiry_id;

    UPDATE car
       SET status = 'AVAILABLE'
     WHERE id = v_car_id AND status = 'RESERVED';

    CALL sp_log_activity(p_user_id, 'RESERVATION', p_reservation_id, 'RESERVATION_CANCELLED',
                         CONCAT('Reservation cancelled by ', LOWER(v_role), ' on car ', v_car_id));
    CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enquiry_id, 'ENQUIRY_CLOSED',
                         CONCAT('Closed (RESERVATION_CANCELLED) on car ', v_car_id));
    COMMIT;
END$$

-- UC13. A dealer records the sale of one of their cars to an AutoHub
-- customer, entering the actual sold price. ONE transaction:
--   * settles overdue items on the car first
--   * identifies the buyer:
--       - if RESERVED: the ACTIVE reservation holder is the buyer
--         (p_buyer_customer_id may be NULL or must match the holder)
--       - if AVAILABLE: dealer picks p_buyer_customer_id from customers
--         with an ACCEPTED enquiry on that car
--   * car becomes SOLD with sold_price and sold_at
--   * buyer's reservation (if any) becomes COMPLETED
--   * buyer's enquiry becomes CLOSED (PURCHASED); any ACTIVE eligibility
--     on it is cleared
--   * all other active (PENDING/ACCEPTED) enquiries on the car become
--     CLOSED (CAR_SOLD), with any ACTIVE eligibility cleared
CREATE PROCEDURE sp_mark_car_sold(
    IN p_user_id           INT UNSIGNED,
    IN p_car_id            INT UNSIGNED,
    IN p_buyer_customer_id INT UNSIGNED,
    IN p_sold_price        DECIMAL(12,2))
BEGIN
    DECLARE v_dealership    INT UNSIGNED;
    DECLARE v_car_dealer    INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_status    VARCHAR(10)  DEFAULT NULL;
    DECLARE v_reg           VARCHAR(12)  DEFAULT NULL;
    DECLARE v_res_id        INT UNSIGNED DEFAULT NULL;
    DECLARE v_buyer_id      INT UNSIGNED DEFAULT NULL;
    DECLARE v_buyer_enq_id  INT UNSIGNED DEFAULT NULL;
    DECLARE v_buyer_elig    VARCHAR(10)  DEFAULT NULL;
    DECLARE v_other_enq_id  INT UNSIGNED;
    DECLARE v_other_elig    VARCHAR(10);
    DECLARE v_closed_others INT DEFAULT 0;
    DECLARE v_done          INT DEFAULT 0;

    DECLARE cur_other_enq CURSOR FOR
        SELECT id, eligibility_status
          FROM enquiry
         WHERE car_id = p_car_id
           AND id <> v_buyer_enq_id
           AND status IN ('PENDING','ACCEPTED')
           FOR UPDATE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_active_dealer(p_user_id, v_dealership);

    IF p_sold_price IS NULL OR p_sold_price <= 0 THEN
        CALL sp_raise(52001, 'Sold price must be greater than 0');
    END IF;

    START TRANSACTION;

    SELECT dealership_id, status, reg_number
      INTO v_car_dealer, v_car_status, v_reg
      FROM car WHERE id = p_car_id FOR UPDATE;

    IF v_car_dealer IS NULL THEN
        CALL sp_raise(52002, 'Car not found');
    ELSEIF v_car_dealer <> v_dealership THEN
        CALL sp_raise(52003, 'You can only sell your own dealership''s cars');
    END IF;

    CALL sp_settle_car_overdue(p_car_id);

    SELECT status INTO v_car_status FROM car WHERE id = p_car_id;

    IF v_car_status = 'SOLD' THEN
        CALL sp_raise(52004, 'This car is already sold');
    ELSEIF v_car_status = 'RESERVED' THEN
        SELECT id, enquiry_id, customer_id
          INTO v_res_id, v_buyer_enq_id, v_buyer_id
          FROM reservation
         WHERE car_id = p_car_id AND status = 'ACTIVE'
         LIMIT 1
           FOR UPDATE;

        IF v_res_id IS NULL THEN
            CALL sp_raise(52004, 'No active reservation found for reserved car');
        END IF;

        IF p_buyer_customer_id IS NOT NULL AND p_buyer_customer_id <> v_buyer_id THEN
            CALL sp_raise(52004, 'A reserved car can only be sold to its reservation holder');
        END IF;

        SELECT eligibility_status INTO v_buyer_elig
          FROM enquiry WHERE id = v_buyer_enq_id FOR UPDATE;
    ELSE
        -- AVAILABLE car: dealer picks buyer from customers with an ACCEPTED enquiry
        IF p_buyer_customer_id IS NULL THEN
            CALL sp_raise(52001, 'Buyer must be selected from customers with an accepted enquiry');
        END IF;

        SELECT id, eligibility_status
          INTO v_buyer_enq_id, v_buyer_elig
          FROM enquiry
         WHERE car_id = p_car_id
           AND customer_id = p_buyer_customer_id
           AND status = 'ACCEPTED'
         LIMIT 1
           FOR UPDATE;

        IF v_buyer_enq_id IS NULL THEN
            CALL sp_raise(52004, 'Selected customer does not have an accepted enquiry for this car');
        END IF;
        SET v_buyer_id = p_buyer_customer_id;
    END IF;

    UPDATE car
       SET status     = 'SOLD',
           sold_price = p_sold_price,
           sold_at    = NOW()
     WHERE id = p_car_id;

    IF v_res_id IS NOT NULL THEN
        UPDATE reservation SET status = 'COMPLETED' WHERE id = v_res_id;
        CALL sp_log_activity(p_user_id, 'RESERVATION', v_res_id, 'RESERVATION_COMPLETED',
                             CONCAT('Car ', p_car_id, ' sold to customer ', v_buyer_id));
    END IF;

    UPDATE enquiry
       SET status                 = 'CLOSED',
           close_reason           = 'PURCHASED',
           eligibility_granted_at = CASE WHEN v_buyer_elig = 'ACTIVE' THEN NULL ELSE eligibility_granted_at END,
           eligibility_expires_at = CASE WHEN v_buyer_elig = 'ACTIVE' THEN NULL ELSE eligibility_expires_at END,
           eligibility_status     = CASE WHEN v_buyer_elig = 'ACTIVE' THEN 'NONE' ELSE eligibility_status END
     WHERE id = v_buyer_enq_id;

    CALL sp_log_activity(p_user_id, 'ENQUIRY', v_buyer_enq_id, 'ENQUIRY_CLOSED',
                         CONCAT('Closed (PURCHASED) on car ', p_car_id));

    -- Close all other active enquiries on this car with reason CAR_SOLD
    SET v_done = 0;
    OPEN cur_other_enq;
    close_loop: LOOP
        FETCH cur_other_enq INTO v_other_enq_id, v_other_elig;
        IF v_done = 1 THEN
            LEAVE close_loop;
        END IF;

        UPDATE enquiry
           SET status                 = 'CLOSED',
               close_reason           = 'CAR_SOLD',
               eligibility_granted_at = CASE WHEN v_other_elig = 'ACTIVE' THEN NULL ELSE eligibility_granted_at END,
               eligibility_expires_at = CASE WHEN v_other_elig = 'ACTIVE' THEN NULL ELSE eligibility_expires_at END,
               eligibility_status     = CASE WHEN v_other_elig = 'ACTIVE' THEN 'NONE' ELSE eligibility_status END
         WHERE id = v_other_enq_id;

        CALL sp_log_activity(p_user_id, 'ENQUIRY', v_other_enq_id, 'ENQUIRY_CLOSED',
                             CONCAT('Closed automatically (CAR_SOLD): car ', p_car_id, ' was sold'));
        SET v_closed_others = v_closed_others + 1;
    END LOOP close_loop;
    CLOSE cur_other_enq;

    CALL sp_log_activity(p_user_id, 'CAR', p_car_id, 'CAR_SOLD',
                         CONCAT(v_reg, ' sold to customer ', v_buyer_id, ' at ',
                                TRIM(TRAILING '.00' FROM p_sold_price), '; ',
                                v_closed_others, ' other enquiries closed'));
    COMMIT;
END$$

-- Admin expiry sweep for the buying workflow:
--   1. Overdue 24h eligibilities -> EXPIRED, enquiry CLOSED (ELIGIBILITY_EXPIRED)
--   2. Overdue 72h reservations -> EXPIRED, enquiry CLOSED (RESERVATION_EXPIRED), car AVAILABLE
--   3. Stale PENDING/ACCEPTED enquiries with no activity for p_inactive_days
--      (default 14) -> CLOSED (INACTIVE). Excludes enquiries with ACTIVE
--      eligibility or an ACTIVE reservation, because their own timers apply.
CREATE PROCEDURE sp_expire_buying_items(
    IN  p_user_id               INT UNSIGNED,
    IN  p_inactive_days         INT,
    OUT p_eligibilities_expired INT,
    OUT p_reservations_expired  INT,
    OUT p_enquiries_inactive    INT)
BEGIN
    DECLARE v_days       INT;
    DECLARE v_last_id    INT UNSIGNED DEFAULT 0;
    DECLARE v_item_id    INT UNSIGNED DEFAULT NULL;
    DECLARE v_car_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_enq_id     INT UNSIGNED DEFAULT NULL;
    DECLARE v_dummy      INT UNSIGNED DEFAULT NULL;

    DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'ADMIN');

    SET v_days = COALESCE(p_inactive_days, 14);
    IF v_days < 1 THEN
        CALL sp_raise(52001, 'Inactive days must be at least 1');
    END IF;

    SET p_eligibilities_expired = 0;
    SET p_reservations_expired  = 0;
    SET p_enquiries_inactive    = 0;

    START TRANSACTION;

    -- 1. Overdue 24-hour eligibilities (lock car first to match lock order)
    SET v_last_id = 0;
    elig_loop: LOOP
        SET v_item_id = NULL;
        SELECT id, car_id INTO v_item_id, v_car_id
          FROM enquiry
         WHERE id > v_last_id
           AND eligibility_status = 'ACTIVE'
           AND eligibility_expires_at <= NOW()
         ORDER BY id ASC
         LIMIT 1;

        IF v_item_id IS NULL THEN
            LEAVE elig_loop;
        END IF;
        SET v_last_id = v_item_id;

        SELECT id INTO v_dummy FROM car WHERE id = v_car_id FOR UPDATE;

        SET v_enq_id = NULL;
        SELECT id INTO v_enq_id
          FROM enquiry
         WHERE id = v_item_id
           AND eligibility_status = 'ACTIVE'
           AND eligibility_expires_at <= NOW()
           FOR UPDATE;

        IF v_enq_id IS NOT NULL THEN
            UPDATE enquiry
               SET eligibility_status = 'EXPIRED',
                   status             = 'CLOSED',
                   close_reason       = 'ELIGIBILITY_EXPIRED'
             WHERE id = v_enq_id;

            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ELIGIBILITY_EXPIRED',
                                 CONCAT('24h eligibility expired for car ', v_car_id));
            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ENQUIRY_CLOSED',
                                 CONCAT('Closed (ELIGIBILITY_EXPIRED) for car ', v_car_id));
            SET p_eligibilities_expired = p_eligibilities_expired + 1;
        END IF;
    END LOOP elig_loop;

    -- 2. Overdue 72-hour reservations
    SET v_last_id = 0;
    res_loop: LOOP
        SET v_item_id = NULL;
        SELECT id, car_id, enquiry_id INTO v_item_id, v_car_id, v_enq_id
          FROM reservation
         WHERE id > v_last_id
           AND status = 'ACTIVE'
           AND expires_at <= NOW()
         ORDER BY id ASC
         LIMIT 1;

        IF v_item_id IS NULL THEN
            LEAVE res_loop;
        END IF;
        SET v_last_id = v_item_id;

        SELECT id INTO v_dummy FROM car WHERE id = v_car_id FOR UPDATE;

        SET v_dummy = NULL;
        SELECT id INTO v_dummy
          FROM reservation
         WHERE id = v_item_id
           AND status = 'ACTIVE'
           AND expires_at <= NOW()
           FOR UPDATE;

        IF v_dummy IS NOT NULL THEN
            UPDATE reservation
               SET status = 'EXPIRED'
             WHERE id = v_item_id;

            UPDATE enquiry
               SET status       = 'CLOSED',
                   close_reason = 'RESERVATION_EXPIRED'
             WHERE id = v_enq_id;

            UPDATE car
               SET status = 'AVAILABLE'
             WHERE id = v_car_id AND status = 'RESERVED';

            CALL sp_log_activity(p_user_id, 'RESERVATION', v_item_id, 'RESERVATION_EXPIRED',
                                 CONCAT('72h reservation expired for car ', v_car_id));
            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ENQUIRY_CLOSED',
                                 CONCAT('Closed (RESERVATION_EXPIRED) for car ', v_car_id));
            SET p_reservations_expired = p_reservations_expired + 1;
        END IF;
    END LOOP res_loop;

    -- 3. Stale PENDING/ACCEPTED enquiries with no activity for v_days days
    SET v_last_id = 0;
    inactive_loop: LOOP
        SET v_item_id = NULL;
        SELECT e.id, e.car_id INTO v_item_id, v_car_id
          FROM enquiry e
         WHERE e.id > v_last_id
           AND e.status IN ('PENDING','ACCEPTED')
           AND e.eligibility_status <> 'ACTIVE'
           AND e.updated_at < NOW() - INTERVAL v_days DAY
           AND NOT EXISTS (SELECT 1 FROM reservation r
                            WHERE r.enquiry_id = e.id AND r.status = 'ACTIVE')
         ORDER BY e.id ASC
         LIMIT 1;

        IF v_item_id IS NULL THEN
            LEAVE inactive_loop;
        END IF;
        SET v_last_id = v_item_id;

        SELECT id INTO v_dummy FROM car WHERE id = v_car_id FOR UPDATE;

        SET v_enq_id = NULL;
        SELECT e.id INTO v_enq_id
          FROM enquiry e
         WHERE e.id = v_item_id
           AND e.status IN ('PENDING','ACCEPTED')
           AND e.eligibility_status <> 'ACTIVE'
           AND e.updated_at < NOW() - INTERVAL v_days DAY
           AND NOT EXISTS (SELECT 1 FROM reservation r
                            WHERE r.enquiry_id = e.id AND r.status = 'ACTIVE')
           FOR UPDATE;

        IF v_enq_id IS NOT NULL THEN
            UPDATE enquiry
               SET status       = 'CLOSED',
                   close_reason = 'INACTIVE'
             WHERE id = v_enq_id;

            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ENQUIRY_CLOSED',
                                 CONCAT('Closed automatically (INACTIVE) after ', v_days,
                                        ' days with no activity'));
            SET p_enquiries_inactive = p_enquiries_inactive + 1;
        END IF;
    END LOOP inactive_loop;

    COMMIT;
END$$


-- =====================================================================
--  SECTION 9: DEALER REPORT
-- =====================================================================

-- UC9. Inventory report for a dealer. A CURSOR walks the dealership's
-- unsold cars (AVAILABLE and RESERVED) with a WHILE loop, and a CASE
-- puts each one into an age bucket (0-2, 3-5, 6-10, 11+ years). OUT
-- parameters carry the totals; the result set carries the buckets.
-- Suspended dealers may still view it.
CREATE PROCEDURE sp_dealer_inventory_report(
    IN  p_user_id       INT UNSIGNED,
    OUT p_total_cars    INT,
    OUT p_total_value   DECIMAL(14,2),
    OUT p_avg_age       DECIMAL(5,1),
    OUT p_sold_count    INT,
    OUT p_sold_revenue  DECIMAL(14,2))
BEGIN
    DECLARE v_dealership INT UNSIGNED;
    DECLARE v_year       INT;
    DECLARE v_price      DECIMAL(12,2);
    DECLARE v_age        INT;
    DECLARE v_age_sum    INT DEFAULT 0;
    DECLARE v_done       INT DEFAULT 0;
    DECLARE v_n1 INT DEFAULT 0;  DECLARE v_v1 DECIMAL(14,2) DEFAULT 0;
    DECLARE v_n2 INT DEFAULT 0;  DECLARE v_v2 DECIMAL(14,2) DEFAULT 0;
    DECLARE v_n3 INT DEFAULT 0;  DECLARE v_v3 DECIMAL(14,2) DEFAULT 0;
    DECLARE v_n4 INT DEFAULT 0;  DECLARE v_v4 DECIMAL(14,2) DEFAULT 0;

    DECLARE cur_cars CURSOR FOR
        SELECT cfg.year, c.price
          FROM car c
          JOIN car_configuration cfg ON cfg.id = c.configuration_id
         WHERE c.dealership_id = v_dealership
           AND c.status IN ('AVAILABLE','RESERVED');

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    CALL sp_require_role(p_user_id, 'DEALER');
    SET v_dealership = fn_user_dealership_id(p_user_id);

    SET p_total_cars  = 0;
    SET p_total_value = 0;

    OPEN cur_cars;
    FETCH cur_cars INTO v_year, v_price;
    WHILE v_done = 0 DO
        SET v_age         = fn_car_age(v_year);
        SET v_age_sum     = v_age_sum + v_age;
        SET p_total_cars  = p_total_cars + 1;
        SET p_total_value = p_total_value + v_price;

        CASE
            WHEN v_age <= 2  THEN SET v_n1 = v_n1 + 1; SET v_v1 = v_v1 + v_price;
            WHEN v_age <= 5  THEN SET v_n2 = v_n2 + 1; SET v_v2 = v_v2 + v_price;
            WHEN v_age <= 10 THEN SET v_n3 = v_n3 + 1; SET v_v3 = v_v3 + v_price;
            ELSE                  SET v_n4 = v_n4 + 1; SET v_v4 = v_v4 + v_price;
        END CASE;

        FETCH cur_cars INTO v_year, v_price;
    END WHILE;
    CLOSE cur_cars;

    IF p_total_cars = 0 THEN
        SET p_avg_age = 0;
    ELSE
        SET p_avg_age = v_age_sum / p_total_cars;
    END IF;

    SELECT COUNT(*), COALESCE(SUM(sold_price), 0)
      INTO p_sold_count, p_sold_revenue
      FROM car
     WHERE dealership_id = v_dealership AND status = 'SOLD';

    SELECT '0-2 years'  AS age_bucket, v_n1 AS cars, v_v1 AS stock_value
    UNION ALL SELECT '3-5 years',  v_n2, v_v2
    UNION ALL SELECT '6-10 years', v_n3, v_v3
    UNION ALL SELECT '11+ years',  v_n4, v_v4;
END$$


-- =====================================================================
--  SECTION 10: ADMIN
-- =====================================================================

-- UC10. Suspend a dealership. ONE transaction:
--   * set the dealership to SUSPENDED (its cars vanish from the public
--     view, its dealers are blocked, and customers cannot newly reserve)
--   * withdraw each of its PENDING offers and any active ACCEPTED offers
--     on OPEN sell requests (a CURSOR with a REPEAT loop)
--   * decline its PENDING enquiries
--   * revoke its ACTIVE eligibilities (after settling any already-overdue
--     eligibilities on its cars)
-- Confirmed sales, ACCEPTED enquiries, ACTIVE reservations and sold cars
-- are left alone (ACCEPTED enquiries and ACTIVE reservations run out on
-- their own timers). Java also removes the dealership's login sessions.
CREATE PROCEDURE sp_suspend_dealership(
    IN  p_user_id               INT UNSIGNED,
    IN  p_dealership_id         INT UNSIGNED,
    OUT p_offers_withdrawn      INT,
    OUT p_enquiries_declined    INT,
    OUT p_eligibilities_revoked INT)
BEGIN
    DECLARE v_status       VARCHAR(10)  DEFAULT NULL;
    DECLARE v_name         VARCHAR(100) DEFAULT NULL;
    DECLARE v_offer_id     INT UNSIGNED;
    DECLARE v_offer_status VARCHAR(10);
    DECLARE v_enq_id       INT UNSIGNED;
    DECLARE v_car_id       INT UNSIGNED;
    DECLARE v_done         INT DEFAULT 0;

    DECLARE cur_offers CURSOR FOR
        SELECT o.id, o.status
          FROM offer o
          JOIN sell_request r ON r.id = o.request_id
         WHERE o.dealership_id = p_dealership_id
           AND (o.status = 'PENDING' OR (o.status = 'ACCEPTED' AND r.status = 'OPEN'))
           FOR UPDATE;

    DECLARE cur_pending_enq CURSOR FOR
        SELECT e.id, e.car_id
          FROM enquiry e
          JOIN car c ON c.id = e.car_id
         WHERE c.dealership_id = p_dealership_id AND e.status = 'PENDING'
           FOR UPDATE;

    DECLARE cur_active_elig CURSOR FOR
        SELECT e.id, e.car_id
          FROM enquiry e
          JOIN car c ON c.id = e.car_id
         WHERE c.dealership_id = p_dealership_id AND e.eligibility_status = 'ACTIVE'
           FOR UPDATE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'ADMIN');

    START TRANSACTION;

    SELECT status, name INTO v_status, v_name
      FROM dealership WHERE id = p_dealership_id FOR UPDATE;

    IF v_status IS NULL THEN
        CALL sp_raise(52002, 'Dealership not found');
    ELSEIF v_status = 'SUSPENDED' THEN
        CALL sp_raise(52004, 'This dealership is already suspended');
    END IF;

    UPDATE dealership SET status = 'SUSPENDED' WHERE id = p_dealership_id;

    -- Withdraw PENDING offers and active ACCEPTED offers
    SET p_offers_withdrawn = 0;
    SET v_done = 0;
    OPEN cur_offers;
    REPEAT
        FETCH cur_offers INTO v_offer_id, v_offer_status;
        IF v_done = 0 THEN
            UPDATE offer SET status = 'WITHDRAWN' WHERE id = v_offer_id;
            CALL sp_log_activity(p_user_id, 'OFFER', v_offer_id, 'OFFER_WITHDRAWN',
                                 CASE WHEN v_offer_status = 'ACCEPTED'
                                      THEN CONCAT('Accepted offer lapsed: ', v_name, ' was suspended')
                                      ELSE CONCAT('Withdrawn: ', v_name, ' was suspended') END);
            SET p_offers_withdrawn = p_offers_withdrawn + 1;
        END IF;
    UNTIL v_done = 1 END REPEAT;
    CLOSE cur_offers;

    -- Decline PENDING enquiries
    SET p_enquiries_declined = 0;
    SET v_done = 0;
    OPEN cur_pending_enq;
    enq_loop: LOOP
        FETCH cur_pending_enq INTO v_enq_id, v_car_id;
        IF v_done = 1 THEN
            LEAVE enq_loop;
        END IF;

        UPDATE enquiry SET status = 'DECLINED' WHERE id = v_enq_id;
        CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ENQUIRY_DECLINED',
                             CONCAT('Declined on car ', v_car_id, ': ', v_name, ' was suspended'));
        SET p_enquiries_declined = p_enquiries_declined + 1;
    END LOOP enq_loop;
    CLOSE cur_pending_enq;

    -- Revoke ACTIVE eligibilities (settle already-expired ones first)
    SET p_eligibilities_revoked = 0;
    SET v_done = 0;
    OPEN cur_active_elig;
    elig_loop: LOOP
        FETCH cur_active_elig INTO v_enq_id, v_car_id;
        IF v_done = 1 THEN
            LEAVE elig_loop;
        END IF;

        IF EXISTS (SELECT 1 FROM enquiry
                    WHERE id = v_enq_id
                      AND eligibility_status = 'ACTIVE'
                      AND eligibility_expires_at <= NOW()) THEN
            UPDATE enquiry
               SET eligibility_status = 'EXPIRED',
                   status             = 'CLOSED',
                   close_reason       = 'ELIGIBILITY_EXPIRED'
             WHERE id = v_enq_id;
            CALL sp_log_activity(NULL, 'ENQUIRY', v_enq_id, 'ELIGIBILITY_EXPIRED',
                                 CONCAT('24h eligibility expired for car ', v_car_id));
            CALL sp_log_activity(NULL, 'ENQUIRY', v_enq_id, 'ENQUIRY_CLOSED',
                                 CONCAT('Closed (ELIGIBILITY_EXPIRED) for car ', v_car_id));
        ELSE
            UPDATE enquiry SET eligibility_status = 'REVOKED' WHERE id = v_enq_id;
            CALL sp_log_activity(p_user_id, 'ENQUIRY', v_enq_id, 'ELIGIBILITY_REVOKED',
                                 CONCAT('Revoked on car ', v_car_id, ': ', v_name, ' was suspended'));
            SET p_eligibilities_revoked = p_eligibilities_revoked + 1;
        END IF;
    END LOOP elig_loop;
    CLOSE cur_active_elig;

    CALL sp_log_activity(p_user_id, 'DEALERSHIP', p_dealership_id, 'DEALERSHIP_SUSPENDED',
                         CONCAT(v_name, ': ', p_offers_withdrawn, ' offers withdrawn, ',
                                p_enquiries_declined, ' enquiries declined, ',
                                p_eligibilities_revoked, ' eligibilities revoked'));
    COMMIT;
END$$

-- Reinstate a suspended dealership. Its cars reappear in the public view
-- by themselves. Withdrawn offers, declined enquiries and revoked
-- eligibilities are not restored.
CREATE PROCEDURE sp_reinstate_dealership(
    IN p_user_id       INT UNSIGNED,
    IN p_dealership_id INT UNSIGNED)
BEGIN
    DECLARE v_status VARCHAR(10)  DEFAULT NULL;
    DECLARE v_name   VARCHAR(100) DEFAULT NULL;

    CALL sp_require_role(p_user_id, 'ADMIN');

    SELECT status, name INTO v_status, v_name
      FROM dealership WHERE id = p_dealership_id;

    IF v_status IS NULL THEN
        CALL sp_raise(52002, 'Dealership not found');
    ELSEIF v_status = 'ACTIVE' THEN
        CALL sp_raise(52004, 'This dealership is already active');
    END IF;

    UPDATE dealership SET status = 'ACTIVE' WHERE id = p_dealership_id;
    CALL sp_log_activity(p_user_id, 'DEALERSHIP', p_dealership_id, 'DEALERSHIP_REINSTATED',
                         CONCAT(v_name, ' reinstated'));
END$$

-- An admin removes any car listing (including SOLD cars if needed).
-- Follows the same settlement steps as dealer removal: settles live
-- enquiries, eligibility and reservations, logs each with "listing
-- removed", logs the removal with the admin's reason, and deletes the car.
CREATE PROCEDURE sp_admin_remove_car(
    IN p_user_id INT UNSIGNED,
    IN p_car_id  INT UNSIGNED,
    IN p_reason  VARCHAR(2000))
BEGIN
    DECLARE v_reg VARCHAR(12) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL sp_require_role(p_user_id, 'ADMIN');

    IF p_reason IS NULL OR TRIM(p_reason) = '' THEN
        CALL sp_raise(52001, 'A reason is required');
    ELSEIF CHAR_LENGTH(p_reason) > 200 THEN
        CALL sp_raise(52001, 'The reason is too long (max 200 characters)');
    END IF;

    START TRANSACTION;

    SELECT reg_number INTO v_reg FROM car WHERE id = p_car_id FOR UPDATE;
    IF v_reg IS NULL THEN
        CALL sp_raise(52002, 'Car not found');
    END IF;

    CALL sp_settle_and_delete_car(
        p_user_id, p_car_id,
        CONCAT(v_reg, ' removed by admin: ', TRIM(p_reason)));

    COMMIT;
END$$

-- UC12. Platform statistics for the admin dashboard. OUT parameters hold
-- the headline numbers (aggregates and scalar subqueries); the result set
-- lists the dealerships that have made at least one sale (GROUP BY with
-- HAVING), best revenue first.
CREATE PROCEDURE sp_platform_stats(
    IN  p_user_id             INT UNSIGNED,
    OUT p_dealerships         INT,
    OUT p_active_dealerships  INT,
    OUT p_customers           INT,
    OUT p_available_cars      INT,
    OUT p_reserved_cars       INT,
    OUT p_sold_cars           INT,
    OUT p_sold_revenue        DECIMAL(14,2),
    OUT p_open_requests       INT,
    OUT p_pending_enquiries   INT,
    OUT p_active_reservations INT)
BEGIN
    CALL sp_require_role(p_user_id, 'ADMIN');

    SELECT COUNT(*), COALESCE(SUM(status = 'ACTIVE'), 0)
      INTO p_dealerships, p_active_dealerships
      FROM dealership;

    SET p_customers = (SELECT COUNT(*) FROM user_account WHERE role = 'CUSTOMER');

    SELECT COALESCE(SUM(status = 'AVAILABLE'), 0),
           COALESCE(SUM(status = 'RESERVED'), 0),
           COALESCE(SUM(status = 'SOLD'), 0),
           COALESCE(SUM(sold_price), 0)
      INTO p_available_cars, p_reserved_cars, p_sold_cars, p_sold_revenue
      FROM car;

    SET p_open_requests =
        (SELECT COUNT(*) FROM sell_request WHERE status = 'OPEN');
    SET p_pending_enquiries =
        (SELECT COUNT(*) FROM enquiry WHERE status = 'PENDING');
    SET p_active_reservations =
        (SELECT COUNT(*) FROM reservation WHERE status = 'ACTIVE');

    SELECT d.id,
           d.name,
           d.city,
           COUNT(c.id)                    AS cars_sold,
           SUM(c.sold_price)              AS revenue,
           ROUND(AVG(c.sold_price), 2)    AS avg_sale_price
      FROM dealership d
      LEFT JOIN car c ON c.dealership_id = d.id AND c.status = 'SOLD'
     GROUP BY d.id, d.name, d.city
    HAVING COUNT(c.id) >= 1
     ORDER BY revenue DESC, cars_sold DESC
     LIMIT 5;
END$$

DELIMITER ;
