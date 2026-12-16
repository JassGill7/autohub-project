-- =====================================================================
--  AutoHub: seed.sql
--  Sample dataset for demonstration and full-load verification.
--
--  RUN ORDER:  schema.sql -> seed.sql -> procedures.sql
--  (Load this BEFORE procedures.sql so historical offers on closed
--   sell requests are loaded before offer triggers are created.)
--
--  TEST LOGINS
--    Admin:     admin@autohub.local           / Admin@123
--    Dealers:   dealer1@apexmotors.in         / Demo@123  (Apex Motors, ACTIVE)
--               dealer2@highwayauto.in        / Demo@123  (Highway Auto Mall, ACTIVE)
--               dealer3@metrowheels.in        / Demo@123  (Metro Wheels, ACTIVE)
--               dealer4@capitaldrive.in       / Demo@123  (Capital Drive, ACTIVE)
--               dealer5@royalcarbazaar.in     / Demo@123  (Royal Car Bazaar, SUSPENDED)
--    Customers: aarav.sharma@example.com .. rohan.bhatia@example.com / Demo@123
-- =====================================================================

USE autohub;

-- ---------------------------------------------------------------------
-- 1. dealerships (5 dealerships: 4 ACTIVE, 1 SUSPENDED)
-- ---------------------------------------------------------------------
INSERT INTO dealership (id, name, city, state, phone, email, status) VALUES
(1, 'Apex Motors',      'Chandigarh', 'Punjab', '9815001001', 'contact@apexmotors.in',     'ACTIVE'),
(2, 'Highway Auto Mall','Ludhiana',   'Punjab', '9815002002', 'sales@highwayauto.in',      'ACTIVE'),
(3, 'Metro Wheels',     'Mohali',     'Punjab', '9815003003', 'hello@metrowheels.in',      'ACTIVE'),
(4, 'Capital Drive',    'New Delhi',  'Delhi',  '9811004004', 'info@capitaldrive.in',      'ACTIVE'),
(5, 'Royal Car Bazaar', 'Jalandhar',  'Punjab', '9815005005', 'support@royalcarbazaar.in', 'SUSPENDED');

-- ---------------------------------------------------------------------
-- 2. user_account (1 ADMIN + 5 DEALERs + 15 CUSTOMERs = 21 accounts)
--    Admin@123 -> e86f78a8a3caf0b60d8e74e5942aa6d86dc150cd3c03338aef25b7d2d7e3acc7
--    Demo@123  -> ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73
-- ---------------------------------------------------------------------
INSERT INTO user_account (id, email, password_hash, full_name, phone, role, dealership_id) VALUES
(1,  'admin@autohub.local',          'e86f78a8a3caf0b60d8e74e5942aa6d86dc150cd3c03338aef25b7d2d7e3acc7', 'Platform Admin',     '9800000001', 'ADMIN',    NULL),

(2,  'dealer1@apexmotors.in',        'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Rajesh Khanna',      '9815001011', 'DEALER',   1),
(3,  'dealer2@highwayauto.in',       'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Simranjit Singh',    '9815002012', 'DEALER',   2),
(4,  'dealer3@metrowheels.in',       'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Neha Kapoor',        '9815003013', 'DEALER',   3),
(5,  'dealer4@capitaldrive.in',      'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Vikram Mehta',       '9811004014', 'DEALER',   4),
(6,  'dealer5@royalcarbazaar.in',    'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Harpreet Sandhu',    '9815005015', 'DEALER',   5),

(7,  'aarav.sharma@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Aarav Sharma',       '9876543201', 'CUSTOMER', NULL),
(8,  'ananya.verma@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Ananya Verma',       '9876543202', 'CUSTOMER', NULL),
(9,  'kabir.singh@example.com',      'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Kabir Singh',        '9876543203', 'CUSTOMER', NULL),
(10, 'meera.nair@example.com',       'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Meera Nair',         '9876543204', 'CUSTOMER', NULL),
(11, 'arjun.patel@example.com',      'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Arjun Patel',        '9876543205', 'CUSTOMER', NULL),
(12, 'diya.malhotra@example.com',    'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Diya Malhotra',      '9876543206', 'CUSTOMER', NULL),
(13, 'vivaan.gupta@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Vivaan Gupta',       '9876543207', 'CUSTOMER', NULL),
(14, 'ishita.joshi@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Ishita Joshi',       '9876543208', 'CUSTOMER', NULL),
(15, 'reyansh.kaur@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Reyansh Kaur',       '9876543209', 'CUSTOMER', NULL),
(16, 'sana.ali@example.com',         'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Sana Ali',           '9876543210', 'CUSTOMER', NULL),
(17, 'aditya.rao@example.com',       'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Aditya Rao',         '9876543211', 'CUSTOMER', NULL),
(18, 'kavya.iyer@example.com',       'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Kavya Iyer',         '9876543212', 'CUSTOMER', NULL),
(19, 'pranav.desai@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Pranav Desai',       '9876543213', 'CUSTOMER', NULL),
(20, 'tara.bose@example.com',        'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Tara Bose',          '9876543214', 'CUSTOMER', NULL),
(21, 'rohan.bhatia@example.com',     'ff96673205dc722320598ebf8f88325b2ac56922d5a2164b5765868274bc0d73', 'Rohan Bhatia',       '9876543215', 'CUSTOMER', NULL);

-- ---------------------------------------------------------------------
-- 3. make (8 manufacturers) & 4. model (18 models)
-- ---------------------------------------------------------------------
INSERT INTO make (id, name) VALUES
(1, 'Maruti Suzuki'),
(2, 'Hyundai'),
(3, 'Tata'),
(4, 'Mahindra'),
(5, 'Honda'),
(6, 'Toyota'),
(7, 'Kia'),
(8, 'Skoda');

INSERT INTO model (id, make_id, name, body_type) VALUES
(1,  1, 'Swift',         'HATCHBACK'),
(2,  1, 'Baleno',        'HATCHBACK'),
(3,  1, 'Ertiga',        'MUV'),
(4,  1, 'Eeco',          'VAN'),
(5,  2, 'Creta',         'SUV'),
(6,  2, 'Verna',         'SEDAN'),
(7,  2, 'i20',           'HATCHBACK'),
(8,  3, 'Nexon',         'SUV'),
(9,  3, 'Harrier',       'SUV'),
(10, 3, 'Tiago',         'HATCHBACK'),
(11, 4, 'Scorpio-N',     'SUV'),
(12, 4, 'Thar',          'SUV'),
(13, 5, 'City',          'SEDAN'),
(14, 5, 'Amaze',         'SEDAN'),
(15, 6, 'Innova Crysta', 'MUV'),
(16, 6, 'Hilux',         'PICKUP'),
(17, 7, 'Seltos',        'SUV'),
(18, 8, 'Slavia',        'SEDAN');

-- ---------------------------------------------------------------------
-- 5. car_configuration (25 distinct configurations)
-- ---------------------------------------------------------------------
INSERT INTO car_configuration (id, model_id, year, fuel, transmission, color) VALUES
(1,  5,  2023, 'PETROL',   'AUTOMATIC', 'White'),   -- Hyundai Creta
(2,  1,  2022, 'PETROL',   'MANUAL',    'Red'),     -- Maruti Swift
(3,  8,  2024, 'ELECTRIC', 'AUTOMATIC', 'Blue'),    -- Tata Nexon EV
(4,  13, 2022, 'HYBRID',   'AUTOMATIC', 'Silver'),  -- Honda City e:HEV
(5,  11, 2023, 'DIESEL',   'AUTOMATIC', 'Black'),   -- Mahindra Scorpio-N
(6,  17, 2023, 'DIESEL',   'MANUAL',    'Grey'),    -- Kia Seltos
(7,  3,  2021, 'CNG',      'MANUAL',    'White'),   -- Maruti Ertiga
(8,  15, 2022, 'DIESEL',   'AUTOMATIC', 'Silver'),  -- Toyota Innova Crysta
(9,  18, 2024, 'PETROL',   'AUTOMATIC', 'Blue'),    -- Skoda Slavia
(10, 2,  2023, 'PETROL',   'MANUAL',    'Blue'),    -- Maruti Baleno
(11, 6,  2023, 'PETROL',   'AUTOMATIC', 'Black'),   -- Hyundai Verna
(12, 9,  2022, 'DIESEL',   'AUTOMATIC', 'Grey'),    -- Tata Harrier
(13, 12, 2024, 'DIESEL',   'MANUAL',    'Red'),     -- Mahindra Thar
(14, 7,  2021, 'PETROL',   'MANUAL',    'White'),   -- Hyundai i20
(15, 14, 2020, 'PETROL',   'AUTOMATIC', 'Silver'),  -- Honda Amaze
(16, 10, 2022, 'CNG',      'MANUAL',    'Grey'),    -- Tata Tiago
(17, 4,  2020, 'CNG',      'MANUAL',    'White'),   -- Maruti Eeco (all NULL images)
(18, 16, 2023, 'DIESEL',   'AUTOMATIC', 'White'),   -- Toyota Hilux
(19, 5,  2021, 'DIESEL',   'MANUAL',    'Black'),   -- Hyundai Creta
(20, 13, 2019, 'PETROL',   'MANUAL',    'White'),   -- Honda City
(21, 1,  2018, 'DIESEL',   'MANUAL',    'Silver'),  -- Maruti Swift
(22, 8,  2020, 'PETROL',   'MANUAL',    'White'),   -- Tata Nexon
(23, 17, 2021, 'PETROL',   'AUTOMATIC', 'Red'),     -- Kia Seltos
(24, 15, 2017, 'DIESEL',   'MANUAL',    'Grey'),    -- Toyota Innova Crysta
(25, 18, 2025, 'PETROL',   'AUTOMATIC', 'White');   -- Skoda Slavia

-- ---------------------------------------------------------------------
-- 6. car (58 physical cars across 5 dealerships)
--    * 45 AVAILABLE (41 public at active dealers, 4 at suspended dealer 5)
--    *  5 RESERVED  (IDs 2, 6, 10, 15 at active dealers; ID 55 at dealer 5)
--    *  8 SOLD      (IDs 5, 13, 20, 26, 33, 40, 48, 52)
-- ---------------------------------------------------------------------
INSERT INTO car (id, reg_number, dealership_id, configuration_id, mileage, price, status, sold_price, sold_at, description, image_url) VALUES
-- Config 1: 2023 Hyundai Creta Petrol Automatic White (5 cars across 3 active dealers)
(1,  'CH01AB1001', 1, 1,  18500, 1495000.00, 'AVAILABLE', NULL, NULL, 'Single owner, full Hyundai service history, panoramic sunroof.', 'https://images.autohub.local/creta-white-1.jpg'),
(2,  'PB10CD1002', 2, 1,  22000, 1460000.00, 'RESERVED',  NULL, NULL, 'Showroom condition, recently serviced, zero dep insurance.',     'https://images.autohub.local/creta-white-2.jpg'),
(3,  'PB65EF1003', 3, 1,  14200, 1525000.00, 'AVAILABLE', NULL, NULL, 'Low mileage SX(O) auto with ventilated seats.',               'https://images.autohub.local/creta-white-3.jpg'),
(4,  'CH01GH1004', 1, 1,  29000, 1410000.00, 'AVAILABLE', NULL, NULL, 'Well maintained family SUV, new tyres fitted.',               NULL),
(5,  'PB10IJ1005', 2, 1,  19800, 1480000.00, 'SOLD',      1445000.00, NOW() - INTERVAL 12 DAY, 'Sold with 1-year dealer warranty.', 'https://images.autohub.local/creta-white-4.jpg'),

-- Config 2: 2022 Maruti Swift Petrol Manual Red (4 cars across 3 active dealers)
(6,  'PB65KL1006', 3, 2,  24000,  645000.00, 'RESERVED',  NULL, NULL, 'City driven hatchback, clean interior, alloy wheels.',        'https://images.autohub.local/swift-red-1.jpg'),
(7,  'DL01MN1007', 4, 2,  31000,  615000.00, 'AVAILABLE', NULL, NULL, 'First owner, smooth clutch and gearbox.',                     NULL),
(8,  'CH01OP1008', 1, 2,  16500,  675000.00, 'AVAILABLE', NULL, NULL, 'Top trim ZXi+ with Apple CarPlay.',                           'https://images.autohub.local/swift-red-2.jpg'),
(9,  'PB10QR1009', 2, 2,  27500,  630000.00, 'AVAILABLE', NULL, NULL, 'Verified odometer, all original paint.',                      'https://images.autohub.local/swift-red-3.jpg'),

-- Config 3: 2024 Tata Nexon Electric Automatic Blue (4 cars across 2 dealers)
(10, 'DL01ST1010', 4, 3,   9500, 1540000.00, 'RESERVED',  NULL, NULL, 'Long range LR variant, fast charger included.',               'https://images.autohub.local/nexon-ev-blue-1.jpg'),
(11, 'CH01UV1011', 1, 3,  11200, 1515000.00, 'AVAILABLE', NULL, NULL, 'Battery warranty active, 360 camera.',                        'https://images.autohub.local/nexon-ev-blue-2.jpg'),
(12, 'DL01WX1012', 4, 3,   6800, 1580000.00, 'AVAILABLE', NULL, NULL, 'Nearly new demo condition EV.',                               'https://images.autohub.local/nexon-ev-blue-3.jpg'),
(13, 'CH01YZ1013', 1, 3,  14000, 1490000.00, 'SOLD',      1465000.00, NOW() - INTERVAL 7 DAY,  'Sold to EV commuter.', 'https://images.autohub.local/nexon-ev-blue-4.jpg'),

-- Config 4: 2022 Honda City Hybrid Automatic Silver (3 cars)
(14, 'DL01AA1014', 4, 4,  21000, 1690000.00, 'AVAILABLE', NULL, NULL, 'e:HEV strong hybrid, ADAS suite, 26 kmpl city economy.',      'https://images.autohub.local/city-silver-1.jpg'),
(15, 'PB65BB1015', 3, 4,  25500, 1640000.00, 'RESERVED',  NULL, NULL, 'Executive sedan, Honda Connect enabled.',                     'https://images.autohub.local/city-silver-2.jpg'),
(16, 'CH01CC1016', 1, 4,  18000, 1720000.00, 'AVAILABLE', NULL, NULL, 'Comprehensive service record at authorized Honda.',           'https://images.autohub.local/city-silver-3.jpg'),

-- Config 5: 2023 Mahindra Scorpio-N Diesel Automatic Black (3 cars)
(17, 'PB10DD1017', 2, 5,  23000, 2150000.00, 'AVAILABLE', NULL, NULL, 'Z8L 4Xplor, captain seats, Sony 12-speaker audio.',           'https://images.autohub.local/scorpion-black-1.jpg'),
(18, 'DL01EE1018', 4, 5,  19500, 2210000.00, 'AVAILABLE', NULL, NULL, 'Highway cruiser, ceramic coated black finish.',               'https://images.autohub.local/scorpion-black-2.jpg'),
(19, 'PB65FF1019', 3, 5,  28000, 2090000.00, 'AVAILABLE', NULL, NULL, '7-seater automatic, scratchless body.',                       NULL),

-- Config 6: 2023 Kia Seltos Diesel Manual Grey (3 cars)
(20, 'CH01GG1020', 1, 6,  20500, 1440000.00, 'SOLD',      1410000.00, NOW() - INTERVAL 18 DAY, 'HTX diesel manual sold.', 'https://images.autohub.local/seltos-grey-1.jpg'),
(21, 'PB10HH1021', 2, 6,  17200, 1475000.00, 'AVAILABLE', NULL, NULL, 'Refined CRDi engine, Bose audio, LED headlamps.',             'https://images.autohub.local/seltos-grey-2.jpg'),
(22, 'PB65II1022', 3, 6,  26400, 1420000.00, 'AVAILABLE', NULL, NULL, 'Single owner, highway mileage.',                              'https://images.autohub.local/seltos-grey-3.jpg'),

-- Config 7: 2021 Maruti Ertiga CNG Manual White (3 cars)
(23, 'PB10JJ1023', 2, 7,  42000,  945000.00, 'AVAILABLE', NULL, NULL, 'Company-fitted S-CNG 7-seater MUV.',                          'https://images.autohub.local/ertiga-white-1.jpg'),
(24, 'DL01KK1024', 4, 7,  36500,  980000.00, 'AVAILABLE', NULL, NULL, 'Family MUV, dual AC, clean upholstery.',                      'https://images.autohub.local/ertiga-white-2.jpg'),
(25, 'PB65LL1025', 3, 7,  48000,  910000.00, 'AVAILABLE', NULL, NULL, 'Regularly serviced, new CNG hydro-test valid.',               NULL),

-- Config 8: 2022 Toyota Innova Crysta Diesel Automatic Silver (3 cars)
(26, 'CH01MM1026', 1, 8,  39000, 2290000.00, 'SOLD',      2240000.00, NOW() - INTERVAL 9 DAY,  'ZX 7-seater sold.', 'https://images.autohub.local/innova-silver-1.jpg'),
(27, 'DL01NN1027', 4, 8,  45000, 2240000.00, 'AVAILABLE', NULL, NULL, '2.4 ZX automatic, leather seats, Toyota Trust certified.',    'https://images.autohub.local/innova-silver-2.jpg'),
(28, 'PB10OO1028', 2, 8,  51000, 2195000.00, 'AVAILABLE', NULL, NULL, 'Bulletproof reliability, captain chairs.',                    'https://images.autohub.local/innova-silver-3.jpg'),

-- Config 9: 2024 Skoda Slavia Petrol Automatic Blue (2 cars)
(29, 'DL01PP1029', 4, 9,   8200, 1590000.00, 'AVAILABLE', NULL, NULL, '1.5 TSI DSG Style, virtual cockpit, ventilated seats.',       'https://images.autohub.local/slavia-blue-1.jpg'),
(30, 'CH01QQ1030', 1, 9,  11400, 1550000.00, 'AVAILABLE', NULL, NULL, 'Crystal Blue, Skoda service pack active.',                    'https://images.autohub.local/slavia-blue-2.jpg'),

-- Config 10: 2023 Maruti Baleno Petrol Manual Blue (2 cars)
(31, 'PB65RR1031', 3, 10, 15800,  765000.00, 'AVAILABLE', NULL, NULL, 'Alpha variant, heads-up display, 360 camera.',                'https://images.autohub.local/baleno-blue-1.jpg'),
(32, 'PB10SS1032', 2, 10, 21300,  740000.00, 'AVAILABLE', NULL, NULL, 'Nexa Blue, single owner, smooth K12N engine.',                'https://images.autohub.local/baleno-blue-2.jpg'),

-- Config 11: 2023 Hyundai Verna Petrol Automatic Black (2 cars)
(33, 'DL01TT1033', 4, 11, 12000, 1510000.00, 'SOLD',      1480000.00, NOW() - INTERVAL 15 DAY, 'SX(O) Turbo DCT sold.', 'https://images.autohub.local/verna-black-1.jpg'),
(34, 'CH01UU1034', 1, 11, 14500, 1535000.00, 'AVAILABLE', NULL, NULL, '1.5 Turbo GDi DCT, ADAS Level 2.',                            'https://images.autohub.local/verna-black-2.jpg'),

-- Config 12: 2022 Tata Harrier Diesel Automatic Grey (2 cars)
(35, 'PB10VV1035', 2, 12, 29500, 1890000.00, 'AVAILABLE', NULL, NULL, 'XZA+ Dark/Grey edition, panoramic sunroof.',                  'https://images.autohub.local/harrier-grey-1.jpg'),
(36, 'PB65WW1036', 3, 12, 34000, 1840000.00, 'AVAILABLE', NULL, NULL, 'JBL 9-speaker system, highway used.',                         'https://images.autohub.local/harrier-grey-2.jpg'),

-- Config 13: 2024 Mahindra Thar Diesel Manual Red (2 cars)
(37, 'CH01XX1037', 1, 13,  8900, 1495000.00, 'AVAILABLE', NULL, NULL, 'LX 4x4 hardtop, off-road ready, stock condition.',            'https://images.autohub.local/thar-red-1.jpg'),
(38, 'DL01YY1038', 4, 13, 12400, 1465000.00, 'AVAILABLE', NULL, NULL, 'Red Rage hardtop, weekend driven only.',                      'https://images.autohub.local/thar-red-2.jpg'),

-- Config 14: 2021 Hyundai i20 Petrol Manual White (2 cars)
(39, 'PB65ZZ1039', 3, 14, 33000,  715000.00, 'AVAILABLE', NULL, NULL, 'Asta(O), wireless charger, sunroof.',                         'https://images.autohub.local/i20-white-1.jpg'),
(40, 'PB10AB1040', 2, 14, 38500,  690000.00, 'SOLD',       670000.00, NOW() - INTERVAL 21 DAY, 'Sold to first-time buyer.', 'https://images.autohub.local/i20-white-2.jpg'),

-- Config 15: 2020 Honda Amaze Petrol Automatic Silver (2 cars)
(41, 'DL01CD1041', 4, 15, 41000,  660000.00, 'AVAILABLE', NULL, NULL, 'VX CVT automatic, paddle shifters, compact sedan.',           'https://images.autohub.local/amaze-silver-1.jpg'),
(42, 'CH01EF1042', 1, 15, 37500,  685000.00, 'AVAILABLE', NULL, NULL, 'Well kept city automatic, full Honda records.',               NULL),

-- Config 16: 2022 Tata Tiago CNG Manual Grey (2 cars)
(43, 'PB10GH1043', 2, 16, 26000,  585000.00, 'AVAILABLE', NULL, NULL, 'iCNG XZ+, twin-cylinder usable boot.',                        'https://images.autohub.local/tiago-grey-1.jpg'),
(44, 'PB65IJ1044', 3, 16, 29000,  570000.00, 'AVAILABLE', NULL, NULL, 'Great fuel economy, clean cabin.',                            'https://images.autohub.local/tiago-grey-2.jpg'),

-- Config 17: 2020 Maruti Eeco CNG Manual White (2 cars, intentionally NULL images to show NULL fallback)
(45, 'PB10KL1045', 2, 17, 54000,  435000.00, 'AVAILABLE', NULL, NULL, '7-seater utility van, factory CNG.',                          NULL),
(46, 'PB65MN1046', 3, 17, 49500,  450000.00, 'AVAILABLE', NULL, NULL, 'Clean commercial-free private registration.',                 NULL),

-- Config 18: 2023 Toyota Hilux Diesel Automatic White (2 cars)
(47, 'DL01OP1047', 4, 18, 16000, 3150000.00, 'AVAILABLE', NULL, NULL, 'High 4x4 AT, roller shutter bed cover installed.',            'https://images.autohub.local/hilux-white-1.jpg'),
(48, 'CH01QR1048', 1, 18, 19200, 3090000.00, 'SOLD',      3020000.00, NOW() - INTERVAL 5 DAY,  'Sold to adventure buyer.', 'https://images.autohub.local/hilux-white-2.jpg'),

-- Config 19: 2021 Hyundai Creta Diesel Manual Black (2 cars)
(49, 'PB10ST1049', 2, 19, 44000, 1260000.00, 'AVAILABLE', NULL, NULL, 'SX 1.5 Diesel, great highway torque.',                        'https://images.autohub.local/creta-black-1.jpg'),
(50, 'DL01UV1050', 4, 19, 48500, 1235000.00, 'AVAILABLE', NULL, NULL, 'Single owner, clutch recently replaced.',                     'https://images.autohub.local/creta-black-2.jpg'),

-- Config 20: 2019 Honda City Petrol Manual White (2 cars)
(51, 'PB65WX1051', 3, 20, 56000,  795000.00, 'AVAILABLE', NULL, NULL, 'i-VTEC VX, sunroof, leather seats.',                          'https://images.autohub.local/city-white-1.jpg'),
(52, 'PB10YZ1052', 2, 20, 62000,  760000.00, 'SOLD',       740000.00, NOW() - INTERVAL 14 DAY, 'Sold after inspection.', 'https://images.autohub.local/city-white-2.jpg'),

-- Config 21: 2018 Maruti Swift Diesel Manual Silver (2 cars)
(53, 'CH01AA1053', 1, 21, 68000,  515000.00, 'AVAILABLE', NULL, NULL, 'DDiS VDi, 25+ kmpl highway mileage.',                         'https://images.autohub.local/swift-silver-1.jpg'),
(54, 'PB08BB1054', 5, 21, 71000,  495000.00, 'AVAILABLE', NULL, NULL, 'Listed by Royal Car Bazaar (currently suspended).',           'https://images.autohub.local/swift-silver-2.jpg'),

-- Config 22–25: Additional mix including suspended dealership cars (IDs 55–57)
(55, 'PB08CC1055', 5, 22, 43000,  695000.00, 'RESERVED',  NULL, NULL, 'Active hold at Royal Car Bazaar (car hidden while suspended).', 'https://images.autohub.local/nexon-white-1.jpg'),
(56, 'PB08DD1056', 5, 23, 35000, 1190000.00, 'AVAILABLE', NULL, NULL, 'Seltos IVT at Royal Car Bazaar (hidden while suspended).',    'https://images.autohub.local/seltos-red-1.jpg'),
(57, 'PB08EE1057', 5, 24, 89000, 1450000.00, 'AVAILABLE', NULL, NULL, 'Innova Crysta 2.4 GX (hidden while suspended).',              'https://images.autohub.local/innova-grey-1.jpg'),
(58, 'DL01FF1058', 4, 25,  3200, 1695000.00, 'AVAILABLE', NULL, NULL, '2025 Prestige Edition, manufacturer warranty until 2029.',    'https://images.autohub.local/slavia-white-1.jpg');

-- ---------------------------------------------------------------------
-- 7. wishlist (publicly listed cars saved by customers)
-- ---------------------------------------------------------------------
INSERT INTO wishlist (customer_id, car_id) VALUES
(7,  1),
(7,  14),
(8,  2),
(8,  29),
(9,  11),
(10, 17),
(11, 31),
(12, 37),
(13, 47),
(14, 58);

-- ---------------------------------------------------------------------
-- 8. sell_request & 9. offer
--    Loaded before procedures.sql so historical offers on closed
--    requests pass without trigger interference.
-- ---------------------------------------------------------------------
INSERT INTO sell_request (id, customer_id, model_id, reg_number, year, mileage, fuel, transmission, color, asking_price, status, created_at) VALUES
(1, 7,  5,  'CH01SR2001', 2021, 34000, 'PETROL', 'AUTOMATIC', 'White',  1180000.00, 'OPEN',      NOW() - INTERVAL 3 DAY),
(2, 10, 1,  'PB10SR2002', 2020, 41000, 'PETROL', 'MANUAL',    'Blue',    520000.00, 'OPEN',      NOW() - INTERVAL 6 DAY),
(3, 13, 13, 'DL01SR2003', 2018, 63000, 'PETROL', 'MANUAL',    'Silver',  640000.00, 'OPEN',      NOW() - INTERVAL 40 DAY), -- stale >30d for sp_expire_old_requests
(4, 15, 8,  'PB65SR2004', 2022, 24000, 'DIESEL', 'MANUAL',    'Grey',    910000.00, 'ACCEPTED',  NOW() - INTERVAL 15 DAY),
(5, 18, 6,  'CH01SR2005', 2019, 52000, 'PETROL', 'AUTOMATIC', 'Black',   780000.00, 'CANCELLED', NOW() - INTERVAL 12 DAY),
(6, 20, 10, 'PB10SR2006', 2017, 69000, 'PETROL', 'MANUAL',    'Red',     360000.00, 'EXPIRED',   NOW() - INTERVAL 50 DAY);

INSERT INTO offer (id, request_id, dealership_id, amount, listing_price, message, status, created_at) VALUES
(1, 1, 1, 1130000.00, 1240000.00, 'Immediate inspection and same-day payment.',    'PENDING',   NOW() - INTERVAL 2 DAY),
(2, 1, 3, 1150000.00, 1255000.00, 'Happy to inspect at your home tomorrow.',        'PENDING',   NOW() - INTERVAL 1 DAY),
(3, 2, 2,  495000.00,  560000.00, 'Subject to clean service record.',               'PENDING',   NOW() - INTERVAL 4 DAY),
(4, 2, 1,  480000.00,  550000.00, 'Withdrawn due to slot constraints.',             'WITHDRAWN', NOW() - INTERVAL 3 DAY),
(5, 3, 4,  590000.00,  675000.00, 'Offer on older request (will decline on expiry).','PENDING',  NOW() - INTERVAL 35 DAY),
(6, 4, 1,  890000.00,  975000.00, 'Accepted offer for Nexon.',                      'ACCEPTED',  NOW() - INTERVAL 14 DAY),
(7, 4, 2,  860000.00,  960000.00, 'Outbid offer.',                                  'DECLINED',  NOW() - INTERVAL 14 DAY),
(8, 5, 3,  730000.00,  815000.00, 'Customer cancelled request.',                    'DECLINED',  NOW() - INTERVAL 11 DAY),
(9, 6, 2,  325000.00,  385000.00, 'Expired request offer.',                         'DECLINED',  NOW() - INTERVAL 45 DAY);

-- ---------------------------------------------------------------------
-- 10. enquiry & 11. reservation (Revised v2 Buying Workflow)
--     Includes live workflows AND already-overdue / stale items to
--     demonstrate sp_expire_buying_items & lazy per-car settlement:
--       * Enq 4  (car 3):  live ACTIVE 24h eligibility (expires +18h)
--       * Enq 5  (car 4):  OVERDUE ACTIVE 24h eligibility (expired -6h)
--       * Res 1  (car 2):  live ACTIVE 72h reservation (expires +48h)
--       * Res 2  (car 6):  live ACTIVE 72h reservation (expires +36h)
--       * Res 3  (car 10): live ACTIVE 72h reservation (expires +60h)
--       * Res 4  (car 15): OVERDUE ACTIVE 72h reservation (expired -8h)
--       * Res 5  (car 55): live ACTIVE 72h reservation at SUSPENDED dealer 5
--       * Enq 14 (car 17): stale PENDING enquiry (updated 20 days ago)
--       * Enq 15 (car 18): stale ACCEPTED enquiry (updated 18 days ago)
-- ---------------------------------------------------------------------
INSERT INTO enquiry (id, car_id, customer_id, message, status, close_reason, eligibility_status, eligibility_granted_at, eligibility_expires_at, created_at, updated_at) VALUES
-- Car 1 (AVAILABLE): 2 ACCEPTED enquiries + 1 PENDING enquiry (ready for dealer to pick buyer or grant eligibility)
(1,  1,  7,  'Interested in viewing this Creta this weekend.',        'ACCEPTED', NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 3 DAY, NOW() - INTERVAL 2 DAY),
(2,  1,  9,  'Is the price negotiable for full cash payment?',        'ACCEPTED', NULL, 'REVOKED', NOW() - INTERVAL 2 DAY, NOW() - INTERVAL 1 DAY, NOW() - INTERVAL 3 DAY, NOW() - INTERVAL 1 DAY),
(3,  1,  11, 'Please share service history availability.',            'PENDING',  NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 12 HOUR, NOW() - INTERVAL 12 HOUR),

-- Car 3 (AVAILABLE): live ACTIVE 24h eligibility (customer 10 can click Reserve)
(4,  3,  10, 'Ready to inspect and reserve today.',                   'ACCEPTED', NULL, 'ACTIVE',  NOW() - INTERVAL 6 HOUR, NOW() + INTERVAL 18 HOUR, NOW() - INTERVAL 2 DAY, NOW() - INTERVAL 6 HOUR),

-- Car 4 (AVAILABLE): OVERDUE 24h eligibility (ready for expiry demo)
(5,  4,  12, 'Please grant reservation eligibility for tomorrow.',    'ACCEPTED', NULL, 'ACTIVE',  NOW() - INTERVAL 30 HOUR, NOW() - INTERVAL 6 HOUR, NOW() - INTERVAL 3 DAY, NOW() - INTERVAL 30 HOUR),

-- Car 2 (RESERVED): holder enquiry + another customer's new enquiry on the reserved car
(6,  2,  8,  'Confirmed interest, proceeding to reserve.',            'ACCEPTED', NULL, 'USED',    NOW() - INTERVAL 26 HOUR, NOW() - INTERVAL 2 HOUR, NOW() - INTERVAL 4 DAY, NOW() - INTERVAL 24 HOUR),
(7,  2,  14, 'Please let me know if the current reservation drops.',  'PENDING',  NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 5 HOUR, NOW() - INTERVAL 5 HOUR),

-- Car 6 (RESERVED): holder enquiry
(8,  6,  15, 'Want to hold the red Swift until Friday.',              'ACCEPTED', NULL, 'USED',    NOW() - INTERVAL 40 HOUR, NOW() - INTERVAL 16 HOUR, NOW() - INTERVAL 5 DAY, NOW() - INTERVAL 36 HOUR),

-- Car 10 (RESERVED): holder enquiry
(9,  10, 16, 'Booking Nexon EV for home charger check.',              'ACCEPTED', NULL, 'USED',    NOW() - INTERVAL 15 HOUR, NOW() + INTERVAL 9 HOUR, NOW() - INTERVAL 3 DAY, NOW() - INTERVAL 12 HOUR),

-- Car 15 (RESERVED, OVERDUE 72h): holder enquiry
(10, 15, 17, 'Holding City Hybrid for bank loan sanction.',           'ACCEPTED', NULL, 'USED',    NOW() - INTERVAL 85 HOUR, NOW() - INTERVAL 61 HOUR, NOW() - INTERVAL 6 DAY, NOW() - INTERVAL 80 HOUR),

-- Car 55 (RESERVED at suspended dealership 5): holder enquiry
(11, 55, 18, 'Reserved before dealership suspension.',                'ACCEPTED', NULL, 'USED',    NOW() - INTERVAL 28 HOUR, NOW() - INTERVAL 4 HOUR, NOW() - INTERVAL 4 DAY, NOW() - INTERVAL 24 HOUR),

-- Additional fresh PENDING & ACCEPTED enquiries on other AVAILABLE cars
(12, 11, 7,  'Looking to compare Nexon EV range.',                    'PENDING',  NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 4 HOUR, NOW() - INTERVAL 4 HOUR),
(13, 29, 8,  'Can I test drive the Slavia 1.5 DSG?',                  'ACCEPTED', NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 2 DAY,  NOW() - INTERVAL 1 DAY),

-- Stale inactive enquiries (> 14 days with no activity, for sp_expire_buying_items demo)
(14, 17, 19, 'Checking Scorpio-N availability.',                      'PENDING',  NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 20 DAY, NOW() - INTERVAL 20 DAY),
(15, 18, 20, 'Discussing financing options for Scorpio-N.',           'ACCEPTED', NULL, 'NONE',    NULL, NULL, NOW() - INTERVAL 22 DAY, NOW() - INTERVAL 18 DAY),

-- Historical terminal enquiries (DECLINED & CLOSED with every close_reason)
(16, 8,  21, 'Lowball offer enquiry.',                                'DECLINED', NULL,                    'NONE',    NULL, NULL, NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(17, 14, 11, 'Found another hybrid closer to home.',                  'CLOSED',   'WITHDRAWN',             'NONE',    NULL, NULL, NOW() - INTERVAL 8 DAY,  NOW() - INTERVAL 7 DAY),
(18, 21, 12, 'Dealer closed after buyer stopped responding.',         'CLOSED',   'CLOSED_BY_DEALER',      'NONE',    NULL, NULL, NOW() - INTERVAL 12 DAY, NOW() - INTERVAL 10 DAY),
(19, 27, 13, 'Missed the 24-hour reserve window.',                    'CLOSED',   'ELIGIBILITY_EXPIRED',   'EXPIRED', NOW() - INTERVAL 7 DAY, NOW() - INTERVAL 6 DAY, NOW() - INTERVAL 9 DAY, NOW() - INTERVAL 6 DAY),
(20, 34, 14, 'Changed mind during 72-hour hold.',                     'CLOSED',   'RESERVATION_CANCELLED', 'USED',    NOW() - INTERVAL 11 DAY, NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 12 DAY, NOW() - INTERVAL 9 DAY),
(21, 37, 15, '72-hour reservation lapsed.',                           'CLOSED',   'RESERVATION_EXPIRED',   'USED',    NOW() - INTERVAL 16 DAY, NOW() - INTERVAL 15 DAY, NOW() - INTERVAL 17 DAY, NOW() - INTERVAL 12 DAY),
(22, 5,  16, 'Completed purchase of Creta.',                          'CLOSED',   'PURCHASED',             'USED',    NOW() - INTERVAL 14 DAY, NOW() - INTERVAL 13 DAY, NOW() - INTERVAL 16 DAY, NOW() - INTERVAL 12 DAY),
(23, 5,  17, 'Interested in Creta before it sold.',                   'CLOSED',   'CAR_SOLD',              'NONE',    NULL, NULL, NOW() - INTERVAL 15 DAY, NOW() - INTERVAL 12 DAY),
(24, 13, 18, 'Completed purchase of Nexon EV.',                       'CLOSED',   'PURCHASED',             'USED',    NOW() - INTERVAL 9 DAY,  NOW() - INTERVAL 8 DAY,  NOW() - INTERVAL 11 DAY, NOW() - INTERVAL 7 DAY),
(25, 43, 21, 'No activity for two weeks.',                            'CLOSED',   'INACTIVE',              'NONE',    NULL, NULL, NOW() - INTERVAL 30 DAY, NOW() - INTERVAL 15 DAY);

INSERT INTO reservation (id, enquiry_id, car_id, customer_id, status, created_at, expires_at, updated_at) VALUES
(1, 6,  2,  8,  'ACTIVE',    NOW() - INTERVAL 24 HOUR, NOW() + INTERVAL 48 HOUR, NOW() - INTERVAL 24 HOUR),
(2, 8,  6,  15, 'ACTIVE',    NOW() - INTERVAL 36 HOUR, NOW() + INTERVAL 36 HOUR, NOW() - INTERVAL 36 HOUR),
(3, 9,  10, 16, 'ACTIVE',    NOW() - INTERVAL 12 HOUR, NOW() + INTERVAL 60 HOUR, NOW() - INTERVAL 12 HOUR),
(4, 10, 15, 17, 'ACTIVE',    NOW() - INTERVAL 80 HOUR, NOW() - INTERVAL 8 HOUR,  NOW() - INTERVAL 80 HOUR), -- OVERDUE 72h reservation
(5, 11, 55, 18, 'ACTIVE',    NOW() - INTERVAL 24 HOUR, NOW() + INTERVAL 48 HOUR, NOW() - INTERVAL 24 HOUR), -- at suspended dealer 5
(6, 20, 34, 14, 'CANCELLED', NOW() - INTERVAL 10 DAY,  NOW() - INTERVAL 7 DAY,   NOW() - INTERVAL 9 DAY),
(7, 21, 37, 15, 'EXPIRED',   NOW() - INTERVAL 15 DAY,  NOW() - INTERVAL 12 DAY,  NOW() - INTERVAL 12 DAY),
(8, 22, 5,  16, 'COMPLETED', NOW() - INTERVAL 13 DAY,  NOW() - INTERVAL 10 DAY,  NOW() - INTERVAL 12 DAY),
(9, 24, 13, 18, 'COMPLETED', NOW() - INTERVAL 8 DAY,   NOW() - INTERVAL 5 DAY,   NOW() - INTERVAL 7 DAY);

-- ---------------------------------------------------------------------
-- 12. activity_log (initial audit history)
-- ---------------------------------------------------------------------
INSERT INTO activity_log (user_id, entity, entity_id, action, details, logged_at) VALUES
(2,    'CAR',          1,  'CAR_ADDED',              'CH01AB1001 listed at 1495000',                    NOW() - INTERVAL 20 DAY),
(3,    'CAR',          5,  'CAR_SOLD',               'PB10IJ1005 sold to customer 16 at 1445000; 1 other enquiries closed', NOW() - INTERVAL 12 DAY),
(2,    'CAR',          13, 'CAR_SOLD',               'CH01YZ1013 sold to customer 18 at 1465000; 0 other enquiries closed', NOW() - INTERVAL 7 DAY),
(1,    'DEALERSHIP',   5,  'DEALERSHIP_SUSPENDED',   'Royal Car Bazaar suspended during seed setup',    NOW() - INTERVAL 2 DAY),
(7,    'SELL_REQUEST', 1,  'SELL_REQUEST_POSTED',    'CH01SR2001 asking 1180000',                       NOW() - INTERVAL 3 DAY),
(2,    'OFFER',        1,  'OFFER_SUBMITTED',        'Offer 1130000 on request 1',                      NOW() - INTERVAL 2 DAY),
(15,   'OFFER',        6,  'OFFER_ACCEPTED',         'Request 4 accepted offer 6; 1 others declined',   NOW() - INTERVAL 14 DAY),
(7,    'ENQUIRY',      1,  'ENQUIRY_SUBMITTED',      'Enquiry submitted for car 1',                     NOW() - INTERVAL 3 DAY),
(2,    'ENQUIRY',      1,  'ENQUIRY_ACCEPTED',       'Enquiry accepted for car 1',                      NOW() - INTERVAL 2 DAY),
(4,    'ENQUIRY',      4,  'ELIGIBILITY_GRANTED',    '24h eligibility granted on car 3',                NOW() - INTERVAL 6 HOUR),
(8,    'RESERVATION',  1,  'RESERVATION_CREATED',    '72h reservation created on car 2',                NOW() - INTERVAL 24 HOUR),
(NULL, 'RESERVATION',  7,  'RESERVATION_EXPIRED',    '72h reservation expired for car 37',              NOW() - INTERVAL 12 DAY),
(NULL, 'ENQUIRY',      25, 'ENQUIRY_CLOSED',         'Closed automatically (INACTIVE) after 14 days with no activity', NOW() - INTERVAL 15 DAY);
