-- =====================================================================
--  AutoHub: schema.sql
--  Requires MySQL 8.0.16+ (CHECK constraints are enforced from 8.0.16)
--
--  WARNING: this script DROPS and recreates the `autohub` database.
--  Run it on a clean setup. Do not run it after loading real data.
--
--  Run with:  mysql -u root -p < schema.sql
-- =====================================================================

DROP DATABASE IF EXISTS autohub;
CREATE DATABASE autohub
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;
USE autohub;

-- ---------------------------------------------------------------------
-- 1. dealership
--    city + state together form the composite attribute "location".
--    Dealerships are created ONLY by an admin (no self-registration),
--    so they start ACTIVE. SUSPENDED dealerships are hidden from public
--    listings (via v_public_listing) and cannot add cars or make offers.
-- ---------------------------------------------------------------------
CREATE TABLE dealership (
    id      INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    name    VARCHAR(100)  NOT NULL,
    city    VARCHAR(60)   NOT NULL,
    state   VARCHAR(60)   NOT NULL,
    phone   VARCHAR(15)   NOT NULL,
    email   VARCHAR(100)  NOT NULL,
    status  ENUM('ACTIVE','SUSPENDED') NOT NULL DEFAULT 'ACTIVE',
    CONSTRAINT pk_dealership PRIMARY KEY (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. user_account
--    One login table for customers, dealership staff and admins.
--      CUSTOMER : self-registers, dealership_id is NULL
--      DEALER   : created by an ADMIN only, must belong to a dealership
--      ADMIN    : seeded in seed.sql (no registration), dealership_id NULL
--    The role rule is enforced by a CHECK, which is why dealership_id
--    uses ON DELETE RESTRICT (MySQL does not allow SET NULL/CASCADE
--    referential actions on a column that appears in a CHECK).
-- ---------------------------------------------------------------------
CREATE TABLE user_account (
    id             INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    email          VARCHAR(100)  NOT NULL,
    password_hash  CHAR(64)      NOT NULL,          -- SHA-256 hex digest (lowercase)
    full_name      VARCHAR(100)  NOT NULL,
    phone          VARCHAR(15)   NOT NULL,
    role           ENUM('CUSTOMER','DEALER','ADMIN') NOT NULL,
    dealership_id  INT UNSIGNED  NULL,              -- set only for DEALER
    CONSTRAINT pk_user_account  PRIMARY KEY (id),
    CONSTRAINT uq_user_email    UNIQUE (email),
    CONSTRAINT fk_user_dealership
        FOREIGN KEY (dealership_id) REFERENCES dealership (id)
        ON DELETE RESTRICT,
    CONSTRAINT chk_user_role_dealership CHECK (
        (role IN ('CUSTOMER','ADMIN') AND dealership_id IS NULL)
        OR
        (role = 'DEALER'              AND dealership_id IS NOT NULL)
    )
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. make  (car manufacturers)
-- ---------------------------------------------------------------------
CREATE TABLE make (
    id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    name  VARCHAR(50)   NOT NULL,
    CONSTRAINT pk_make      PRIMARY KEY (id),
    CONSTRAINT uq_make_name UNIQUE (name)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. model
-- ---------------------------------------------------------------------
CREATE TABLE model (
    id         INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    make_id    INT UNSIGNED  NOT NULL,
    name       VARCHAR(60)   NOT NULL,
    body_type  ENUM('SEDAN','HATCHBACK','SUV','MUV','COUPE','CONVERTIBLE','PICKUP','VAN')
               NOT NULL,
    CONSTRAINT pk_model PRIMARY KEY (id),
    CONSTRAINT uq_model_make_name UNIQUE (make_id, name),
    INDEX idx_model_make_id (make_id),
    CONSTRAINT fk_model_make
        FOREIGN KEY (make_id) REFERENCES make (id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. car_configuration  (system-managed vehicle specification identity)
--    Groups identical physical cars that share model (and make), year,
--    fuel, transmission and color. Dealers and customers never create or
--    edit configuration rows directly; procedures resolve or create the
--    matching configuration whenever a car is added, edited or acquired.
-- ---------------------------------------------------------------------
CREATE TABLE car_configuration (
    id            INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    model_id      INT UNSIGNED  NOT NULL,
    year          SMALLINT      NOT NULL,
    fuel          ENUM('PETROL','DIESEL','CNG','ELECTRIC','HYBRID') NOT NULL,
    transmission  ENUM('MANUAL','AUTOMATIC') NOT NULL,
    color         VARCHAR(30)   NOT NULL,
    CONSTRAINT pk_car_configuration PRIMARY KEY (id),
    CONSTRAINT uq_car_config UNIQUE (model_id, year, fuel, transmission, color),
    CONSTRAINT chk_cfg_year  CHECK (year >= 1990),
    INDEX idx_cfg_year (year),
    CONSTRAINT fk_cfg_model
        FOREIGN KEY (model_id) REFERENCES model (id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. car  (individual physical inventory managed by dealerships)
--    Each physical car links to one car_configuration for its shared
--    specifications, while keeping its own dealership, registration
--    number, mileage, price, status, sale details, description and image.
--    "Age" is a derived attribute computed from configuration.year via
--    fn_car_age; upper year validation (<= current year) lives in the
--    procedures because CHECK cannot use CURDATE().
--
--    Status lifecycle:
--      AVAILABLE  publicly listed and open for enquiries/eligibility
--      RESERVED   held for 72h under an ACTIVE reservation; stays on the
--                 public listing with a Reserved flag and still accepts
--                 new enquiries, though eligibility cannot be granted
--      SOLD       set only by sp_mark_car_sold with sold_price/sold_at;
--                 leaves public inventory and cannot be removed by dealer
--    There is no "unlisted" status: removing a listing deletes the car.
-- ---------------------------------------------------------------------
CREATE TABLE car (
    id                INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    reg_number        VARCHAR(12)    NOT NULL,          -- e.g. PB10AB1234
    dealership_id     INT UNSIGNED   NOT NULL,
    configuration_id  INT UNSIGNED   NOT NULL,
    mileage           INT            NOT NULL,          -- in km
    price             DECIMAL(12,2)  NOT NULL,
    status            ENUM('AVAILABLE','RESERVED','SOLD') NOT NULL DEFAULT 'AVAILABLE',
    sold_price        DECIMAL(12,2)  NULL,              -- set when SOLD
    sold_at           TIMESTAMP      NULL DEFAULT NULL, -- set when SOLD
    description       TEXT           NULL,
    image_url         VARCHAR(255)   NULL,
    CONSTRAINT pk_car PRIMARY KEY (id),
    CONSTRAINT uq_car_reg_number UNIQUE (reg_number),
    CONSTRAINT chk_car_mileage CHECK (mileage >= 0),
    CONSTRAINT chk_car_price   CHECK (price > 0),
    CONSTRAINT chk_car_sold    CHECK (
        (status = 'SOLD' AND sold_price IS NOT NULL AND sold_price > 0
                         AND sold_at IS NOT NULL)
        OR
        (status IN ('AVAILABLE','RESERVED') AND sold_price IS NULL AND sold_at IS NULL)
    ),
    INDEX idx_car_price            (price),
    INDEX idx_car_status           (status),
    INDEX idx_car_dealership_id    (dealership_id),
    INDEX idx_car_configuration_id (configuration_id),
    CONSTRAINT fk_car_dealership
        FOREIGN KEY (dealership_id) REFERENCES dealership (id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_car_configuration
        FOREIGN KEY (configuration_id) REFERENCES car_configuration (id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. wishlist  (M:N between customers and cars)
--    Rules enforced in the toggle-wishlist procedure (a CHECK cannot
--    look at other tables):
--      * only CUSTOMER users have a wishlist
--      * a car can be ADDED only while it is publicly listed
--        (car AVAILABLE/RESERVED and its dealership ACTIVE, i.e. visible
--        in v_public_listing). A customer can always REMOVE a car.
--    Cars that later become SOLD or hidden stay in the table but drop
--    out of the wishlist page, which reads through v_public_listing.
-- ---------------------------------------------------------------------
CREATE TABLE wishlist (
    customer_id  INT UNSIGNED  NOT NULL,
    car_id       INT UNSIGNED  NOT NULL,
    CONSTRAINT pk_wishlist PRIMARY KEY (customer_id, car_id),
    INDEX idx_wishlist_car_id (car_id),
    CONSTRAINT fk_wishlist_customer
        FOREIGN KEY (customer_id) REFERENCES user_account (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_wishlist_car
        FOREIGN KEY (car_id) REFERENCES car (id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 8. sell_request  (customer wants to sell a car to dealerships)
--    Carries everything needed to create a `car` row on confirmation.
-- ---------------------------------------------------------------------
CREATE TABLE sell_request (
    id            INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    customer_id   INT UNSIGNED   NOT NULL,
    model_id      INT UNSIGNED   NOT NULL,
    reg_number    VARCHAR(12)    NOT NULL,
    year          SMALLINT       NOT NULL,
    mileage       INT            NOT NULL,
    fuel          ENUM('PETROL','DIESEL','CNG','ELECTRIC','HYBRID') NOT NULL,
    transmission  ENUM('MANUAL','AUTOMATIC') NOT NULL,
    color         VARCHAR(30)    NOT NULL,
    asking_price  DECIMAL(12,2)  NOT NULL,
    status        ENUM('OPEN','ACCEPTED','COMPLETED','CANCELLED','EXPIRED') NOT NULL DEFAULT 'OPEN',
    created_at    TIMESTAMP      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_sell_request PRIMARY KEY (id),
    CONSTRAINT chk_sr_year     CHECK (year >= 1990),
    CONSTRAINT chk_sr_mileage  CHECK (mileage >= 0),
    CONSTRAINT chk_sr_price    CHECK (asking_price > 0),
    INDEX idx_sr_customer_id (customer_id),
    INDEX idx_sr_model_id    (model_id),
    INDEX idx_sr_status      (status),
    CONSTRAINT fk_sr_customer
        FOREIGN KEY (customer_id) REFERENCES user_account (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_sr_model
        FOREIGN KEY (model_id) REFERENCES model (id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 9. offer  (dealership's response to a sell request)
--    amount        = what the dealer will pay the customer
--    listing_price = price the car will be listed at once confirmed
--    accepted_flag enforces at most one active ACCEPTED offer per request.
-- ---------------------------------------------------------------------
CREATE TABLE offer (
    id             INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    request_id     INT UNSIGNED   NOT NULL,
    dealership_id  INT UNSIGNED   NOT NULL,
    amount         DECIMAL(12,2)  NOT NULL,
    listing_price  DECIMAL(12,2)  NOT NULL,
    message        VARCHAR(500)   NULL,
    status         ENUM('PENDING','ACCEPTED','CONFIRMED','DECLINED','WITHDRAWN','CLOSED') NOT NULL DEFAULT 'PENDING',
    created_at     TIMESTAMP      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    accepted_flag  TINYINT GENERATED ALWAYS AS
                   (CASE WHEN status = 'ACCEPTED' THEN 1 END) VIRTUAL,
    CONSTRAINT pk_offer PRIMARY KEY (id),
    CONSTRAINT uq_offer_request_dealership UNIQUE (request_id, dealership_id),
    CONSTRAINT uq_offer_one_accepted       UNIQUE (request_id, accepted_flag),
    CONSTRAINT chk_offer_amount        CHECK (amount > 0),
    CONSTRAINT chk_offer_listing_price CHECK (listing_price > 0),
    INDEX idx_offer_dealership_id (dealership_id),
    CONSTRAINT fk_offer_request
        FOREIGN KEY (request_id) REFERENCES sell_request (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_offer_dealership
        FOREIGN KEY (dealership_id) REFERENCES dealership (id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 10. enquiry  (customer enquiry & 24h reservation eligibility)
--    Enquiry statuses:
--      PENDING   submitted, awaiting dealership review
--      ACCEPTED  dealership accepted; contact details shared
--      DECLINED  dealership rejected at initial review (terminal)
--      CLOSED    ended from any active state (terminal; carries close_reason)
--
--    Eligibility (folded into enquiry, no separate table):
--      NONE      never granted (or cleared)
--      ACTIVE    granted for 24h; at most one ACTIVE per car
--      USED      customer confirmed the reservation
--      REVOKED   dealer withdrew it before use (enquiry stays ACCEPTED)
--      EXPIRED   24h lapsed unused (enquiry becomes CLOSED: ELIGIBILITY_EXPIRED)
--
--    Two virtual generated columns enforce active uniqueness at DB level:
--      uq_enq_one_active:      at most one PENDING/ACCEPTED per (car, customer)
--      uq_enq_one_active_elig: at most one ACTIVE eligibility per car
-- ---------------------------------------------------------------------
CREATE TABLE enquiry (
    id                      INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    car_id                  INT UNSIGNED  NOT NULL,
    customer_id             INT UNSIGNED  NOT NULL,
    message                 VARCHAR(255)  NULL,
    status                  ENUM('PENDING','ACCEPTED','DECLINED','CLOSED')
                            NOT NULL DEFAULT 'PENDING',
    close_reason            ENUM(
                                'WITHDRAWN',
                                'CLOSED_BY_DEALER',
                                'ELIGIBILITY_EXPIRED',
                                'RESERVATION_EXPIRED',
                                'RESERVATION_CANCELLED',
                                'CAR_SOLD',
                                'PURCHASED',
                                'INACTIVE'
                            ) NULL,
    eligibility_status      ENUM('NONE','ACTIVE','USED','REVOKED','EXPIRED')
                            NOT NULL DEFAULT 'NONE',
    eligibility_granted_at  TIMESTAMP     NULL DEFAULT NULL,
    eligibility_expires_at  TIMESTAMP     NULL DEFAULT NULL,
    created_at              TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at              TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP
                            ON UPDATE CURRENT_TIMESTAMP,
    active_flag             TINYINT GENERATED ALWAYS AS
                            (CASE WHEN status IN ('PENDING','ACCEPTED') THEN 1 END) VIRTUAL,
    elig_active_flag        TINYINT GENERATED ALWAYS AS
                            (CASE WHEN eligibility_status = 'ACTIVE' THEN 1 END) VIRTUAL,
    CONSTRAINT pk_enquiry PRIMARY KEY (id),
    CONSTRAINT uq_enq_one_active      UNIQUE (car_id, customer_id, active_flag),
    CONSTRAINT uq_enq_one_active_elig UNIQUE (car_id, elig_active_flag),
    CONSTRAINT chk_enq_close_reason CHECK (
        (status = 'CLOSED' AND close_reason IS NOT NULL)
        OR
        (status <> 'CLOSED' AND close_reason IS NULL)
    ),
    CONSTRAINT chk_enq_elig_state CHECK (
        (eligibility_status = 'NONE'  AND eligibility_granted_at IS NULL
                                      AND eligibility_expires_at IS NULL)
        OR
        (eligibility_status <> 'NONE' AND eligibility_granted_at IS NOT NULL
                                      AND eligibility_expires_at IS NOT NULL)
    ),
    CONSTRAINT chk_enq_elig_requires_accepted CHECK (
        eligibility_status <> 'ACTIVE' OR status = 'ACCEPTED'
    ),
    INDEX idx_enq_customer_id  (customer_id),
    INDEX idx_enq_car_status   (car_id, status),
    INDEX idx_enq_elig_expires (eligibility_status, eligibility_expires_at),
    CONSTRAINT fk_enq_car
        FOREIGN KEY (car_id) REFERENCES car (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_enq_customer
        FOREIGN KEY (customer_id) REFERENCES user_account (id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 11. reservation  (72-hour exclusive hold created from ACTIVE eligibility)
--     Statuses:
--       ACTIVE     held exclusively for the customer for 72h (car RESERVED)
--       CANCELLED  cancelled by customer or dealer (car AVAILABLE)
--       EXPIRED    72h passed without a sale (car AVAILABLE)
--       COMPLETED  the customer bought the car (car SOLD)
--
--     uq_res_one_active ensures at most one ACTIVE reservation per car.
--     uq_res_enquiry ensures at most one reservation per enquiry.
-- ---------------------------------------------------------------------
CREATE TABLE reservation (
    id           INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    enquiry_id   INT UNSIGNED  NOT NULL,
    car_id       INT UNSIGNED  NOT NULL,
    customer_id  INT UNSIGNED  NOT NULL,
    status       ENUM('ACTIVE','CANCELLED','EXPIRED','COMPLETED')
                 NOT NULL DEFAULT 'ACTIVE',
    created_at   TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at   TIMESTAMP     NOT NULL,
    updated_at   TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP
                 ON UPDATE CURRENT_TIMESTAMP,
    active_flag  TINYINT GENERATED ALWAYS AS
                 (CASE WHEN status = 'ACTIVE' THEN 1 END) VIRTUAL,
    CONSTRAINT pk_reservation PRIMARY KEY (id),
    CONSTRAINT uq_res_enquiry    UNIQUE (enquiry_id),
    CONSTRAINT uq_res_one_active UNIQUE (car_id, active_flag),
    INDEX idx_res_customer_id    (customer_id),
    INDEX idx_res_status_expires (status, expires_at),
    CONSTRAINT fk_res_enquiry
        FOREIGN KEY (enquiry_id) REFERENCES enquiry (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_res_car
        FOREIGN KEY (car_id) REFERENCES car (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_res_customer
        FOREIGN KEY (customer_id) REFERENCES user_account (id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 12. activity_log  (audit trail)
--     user_id is NULL for system actions (triggers, lazy settlement,
--     expiry job) and is set to NULL if the user is deleted, so history
--     is never lost.
-- ---------------------------------------------------------------------
CREATE TABLE activity_log (
    id         INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    user_id    INT UNSIGNED  NULL,
    entity     VARCHAR(30)   NOT NULL,      -- e.g. CAR, ENQUIRY, RESERVATION, OFFER
    entity_id  INT UNSIGNED  NULL,
    action     VARCHAR(40)   NOT NULL,      -- e.g. PRICE_CHANGE, ELIGIBILITY_GRANTED
    details    VARCHAR(255)  NULL,
    logged_at  TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_activity_log PRIMARY KEY (id),
    INDEX idx_log_user_id (user_id),
    INDEX idx_log_entity  (entity, entity_id),
    CONSTRAINT fk_log_user
        FOREIGN KEY (user_id) REFERENCES user_account (id)
        ON DELETE SET NULL
) ENGINE=InnoDB;
