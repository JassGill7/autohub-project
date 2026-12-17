package com.autohub.api;

import com.autohub.api.dto.CreateDealershipRequest;
import com.autohub.api.dto.CreateDealershipResponse;
import com.autohub.dao.AutoHubDao;
import com.autohub.dao.Database;
import com.autohub.exception.ApiException;
import com.autohub.service.CreateDealershipCommand;
import com.autohub.service.DealershipService;
import com.autohub.service.SessionManager;
import com.autohub.service.SessionManager.Session;
import com.autohub.util.Json;
import com.autohub.util.PasswordHasher;
import com.google.gson.JsonObject;
import com.google.gson.JsonSyntaxException;
import com.sun.net.httpserver.Headers;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpHandler;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.math.BigDecimal;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public final class ApiHandler implements HttpHandler {
    private static final SessionManager SESSIONS = new SessionManager();
    private final DealershipService dealershipService;

    public ApiHandler(DealershipService dealershipService) {
        this.dealershipService = Objects.requireNonNull(dealershipService);
    }

    @Override
    public void handle(HttpExchange exchange) throws IOException {
        Headers h = exchange.getResponseHeaders();
        h.add("Access-Control-Allow-Origin", "*");
        h.add("Access-Control-Allow-Headers", "Authorization, Content-Type");
        h.add("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS");
        h.add("Content-Type", "application/json; charset=utf-8");
        if ("OPTIONS".equals(exchange.getRequestMethod())) {
            exchange.sendResponseHeaders(204, -1);
            exchange.close();
            return;
        }
        try {
            dispatch(exchange);
        } catch (ApiException e) {
            send(exchange, e.status, Json.error(e.getMessage()));
        } catch (SQLException e) {
            int status = Database.httpStatus(e);
            send(exchange, status, Json.error(Database.message(e)));
        } catch (Exception e) {
            e.printStackTrace();
            send(exchange, 500, Json.error("Internal server error"));
        } finally {
            exchange.close();
        }
    }

    private void dispatch(HttpExchange x) throws Exception {
        String method = x.getRequestMethod();
        String path = x.getRequestURI().getPath();
        String query = x.getRequestURI().getRawQuery();
        Map<String, String> params = queryParams(query);
        JsonObject body = method.equals("GET") ? new JsonObject() : body(x);

        if (method.equals("POST") && path.equals("/api/auth/register")) {
            register(x, body); return;
        }
        if (method.equals("POST") && path.equals("/api/auth/login")) {
            login(x, body); return;
        }
        if (method.equals("POST") && path.equals("/api/auth/logout")) {
            logout(x); return;
        }
        if (method.equals("POST") && path.equals("/api/auth/change-password")) {
            changePassword(x, body); return;
        }
        if (method.equals("GET") && path.equals("/api/account/profile")) {
            accountProfile(x); return;
        }
        if (method.equals("GET") && path.equals("/api/catalog")) {
            catalog(x); return;
        }
        if (method.equals("GET") && path.equals("/api/cars")) {
            searchCars(x, params); return;
        }
        Matcher config = match("^/api/configurations/(\\d+)/cars$", path);
        if (method.equals("GET") && config.matches()) {
            configurationCars(x, config.group(1), params); return;
        }
        if (method.equals("GET") && path.equals("/api/wishlist")) {
            wishlist(x); return;
        }
        Matcher wish = match("^/api/wishlist/(\\d+)$", path);
        if (method.equals("POST") && wish.matches()) {
            toggleWishlist(x, wish.group(1)); return;
        }
        if (method.equals("POST") && path.equals("/api/enquiries")) {
            submitEnquiry(x, body); return;
        }
        if (method.equals("GET") && path.equals("/api/my/enquiries")) {
            myEnquiries(x); return;
        }
        Matcher enquiryAction = match("^/api/enquiries/(\\d+)/([a-z-]+)$", path);
        if (method.equals("POST") && enquiryAction.matches()) {
            enquiryAction(x, enquiryAction.group(1), enquiryAction.group(2)); return;
        }
        if (method.equals("GET") && path.equals("/api/my/reservations")) {
            myReservations(x); return;
        }
        Matcher reservationAction = match("^/api/reservations/(\\d+)/cancel$", path);
        if (method.equals("POST") && reservationAction.matches()) {
            cancelReservation(x, reservationAction.group(1)); return;
        }
        if (method.equals("GET") && path.equals("/api/dealer/enquiries")) {
            dealerEnquiries(x); return;
        }
        if (method.equals("GET") && path.equals("/api/dealer/cars")) {
            dealerCars(x); return;
        }
        if (method.equals("GET") && path.equals("/api/dealer/report")) {
            dealerReport(x); return;
        }
        if (method.equals("GET") && path.equals("/api/dealer/reservations")) {
            dealerReservations(x); return;
        }
        if (method.equals("GET") && path.equals("/api/dealer/offers")) {
            dealerOffers(x); return;
        }
        if (method.equals("POST") && path.equals("/api/dealer/cars")) {
            addCar(x, body); return;
        }
        Matcher dealerCar = match("^/api/dealer/cars/(\\d+)$", path);
        if (method.equals("PUT") && dealerCar.matches()) {
            updateCar(x, dealerCar.group(1), body); return;
        }
        if (method.equals("DELETE") && dealerCar.matches()) {
            removeCar(x, dealerCar.group(1)); return;
        }
        Matcher dealerSell = match("^/api/dealer/cars/(\\d+)/sell$", path);
        if (method.equals("POST") && dealerSell.matches()) {
            markSold(x, dealerSell.group(1), body); return;
        }
        Matcher dealerReservation = match("^/api/dealer/reservations/(\\d+)/cancel$", path);
        if (method.equals("POST") && dealerReservation.matches()) {
            cancelReservation(x, dealerReservation.group(1)); return;
        }
        if (method.equals("POST") && path.equals("/api/sell-requests")) {
            postSellRequest(x, body); return;
        }
        if (method.equals("GET") && path.equals("/api/sell-requests")) {
            sellRequests(x); return;
        }
        Matcher requestOffers = match("^/api/sell-requests/(\\d+)/offers$", path);
        if (requestOffers.matches()) {
            if (method.equals("GET")) { requestOffers(x, requestOffers.group(1)); return; }
            if (method.equals("POST")) { submitOffer(x, requestOffers.group(1), body); return; }
        }
        Matcher sellAction = match("^/api/sell-requests/(\\d+)/([a-z-]+)$", path);
        if (method.equals("POST") && sellAction.matches()) {
            sellRequestAction(x, sellAction.group(1), sellAction.group(2)); return;
        }
        Matcher offerAction = match("^/api/offers/(\\d+)/([a-z-]+)$", path);
        if (method.equals("POST") && offerAction.matches()) {
            offerAction(x, offerAction.group(1), offerAction.group(2)); return;
        }
        if (method.equals("POST") && path.equals("/api/admin/dealerships")) {
            createDealership(x, body); return;
        }
        if (method.equals("GET") && path.equals("/api/admin/dealerships")) {
            dealerships(x); return;
        }
        Matcher dealershipAction = match("^/api/admin/dealerships/(\\d+)/([a-z-]+)$", path);
        if (method.equals("POST") && dealershipAction.matches()) {
            dealershipAction(x, dealershipAction.group(1), dealershipAction.group(2)); return;
        }
        Matcher adminCar = match("^/api/admin/cars/(\\d+)$", path);
        if (method.equals("DELETE") && adminCar.matches()) {
            adminRemoveCar(x, adminCar.group(1), body); return;
        }
        if (method.equals("POST") && path.equals("/api/admin/expire-buying")) {
            expireBuying(x, body); return;
        }
        if (method.equals("POST") && path.equals("/api/admin/expire-requests")) {
            expireRequests(x, body); return;
        }
        if (method.equals("GET") && path.equals("/api/admin/stats")) {
            adminStats(x); return;
        }
        if (method.equals("GET") && path.equals("/api/admin/activity-log")) {
            activityLog(x); return;
        }
        send(x, 404, Json.error("Route not found"));
    }

    private static void register(HttpExchange x, JsonObject b) throws Exception {
        String email = requireString(b, "email", "Email");
        String password = requireString(b, "password", "Password");
        String fullName = requireString(b, "fullName", "Full name");
        String phone = requireString(b, "phone", "Phone");
        try (Connection c = Database.connection()) {
            CallableStatement s = c.prepareCall("{call sp_register_customer(?,?,?,?,?)}");
            s.setString(1, email);
            s.setString(2, PasswordHasher.hash(password));
            s.setString(3, fullName);
            s.setString(4, phone);
            s.registerOutParameter(5, Types.INTEGER);
            s.execute();
            send(x, 201, Json.encode(Map.of("userId", s.getInt(5))));
        }
    }

    private static void login(HttpExchange x, JsonObject b) throws Exception {
        String email = requireString(b, "email", "Email");
        String password = requireString(b, "password", "Password");
        try (Connection c = Database.connection();
             PreparedStatement s = c.prepareStatement(
                 "SELECT id,email,full_name,role,dealership_id,password_hash FROM user_account WHERE email=?")) {
            s.setString(1, email);
            ResultSet r = s.executeQuery();
            if (!r.next()) throw bad(404, "Invalid email or password");
            if (!r.getString("password_hash").equals(PasswordHasher.hash(password)))
                throw bad(401, "Invalid email or password");
            if ("DEALER".equals(r.getString("role"))) {
                PreparedStatement d = c.prepareStatement("SELECT status FROM dealership WHERE id=?");
                d.setInt(1, r.getInt("dealership_id"));
                ResultSet dr = d.executeQuery();
                if (dr.next() && "SUSPENDED".equals(dr.getString("status")))
                    throw bad(403, "Your dealership is suspended");
            }
            String token = SESSIONS.create(r.getInt("id"), r.getString("role"),
                r.getObject("dealership_id") == null ? null : r.getInt("dealership_id"));
            Map<String,Object> out = new LinkedHashMap<>();
            out.put("token", token);
            Map<String,Object> user = new LinkedHashMap<>();
            user.put("id", r.getInt("id"));
            user.put("email", r.getString("email"));
            user.put("fullName", r.getString("full_name"));
            user.put("role", r.getString("role"));
            user.put("dealershipId", r.getObject("dealership_id"));
            out.put("user", user);
            send(x, 200, Json.encode(out));
        }
    }

    private static void logout(HttpExchange x) throws Exception {
        SESSIONS.invalidate(bearer(x));
        send(x, 200, Json.encode(Map.of("ok", true)));
    }

    private static void changePassword(HttpExchange x, JsonObject b) throws Exception {
        Session session = require(x, null);
        String oldPassword = requireString(b, "oldPassword", "Current password");
        String newPassword = requireString(b, "newPassword", "New password");
        try (Connection c = Database.connection();
             CallableStatement s = c.prepareCall("{call sp_change_password(?,?,?)}")) {
            s.setInt(1, session.userId());
            s.setString(2, PasswordHasher.hash(oldPassword));
            s.setString(3, PasswordHasher.hash(newPassword));
            s.execute();
            send(x, 200, Json.encode(Map.of("ok", true)));
        }
    }

    private static void accountProfile(HttpExchange x) throws Exception {
        Session session=require(x,null);
        try (Connection c=Database.connection();
             PreparedStatement s=c.prepareStatement(
                 "SELECT id,email,full_name,phone,role,dealership_id FROM user_account WHERE id=?")) {
            s.setInt(1,session.userId());
            ResultSet r=s.executeQuery();
            if(!r.next()) throw bad(404,"Account not found");
            Map<String,Object> profile=new LinkedHashMap<>();
            profile.put("id",r.getInt("id"));
            profile.put("email",r.getString("email"));
            profile.put("fullName",r.getString("full_name"));
            profile.put("phone",r.getString("phone"));
            profile.put("role",r.getString("role"));
            profile.put("dealershipId",r.getObject("dealership_id"));
            if(r.getObject("dealership_id")!=null) {
                try(PreparedStatement d=c.prepareStatement(
                    "SELECT id,name,city,state,phone,email,status FROM dealership WHERE id=?")) {
                    d.setInt(1,r.getInt("dealership_id"));
                    ResultSet dr=d.executeQuery();
                    if(dr.next()) {
                        Map<String,Object> dealership=new LinkedHashMap<>();
                        dealership.put("id",dr.getInt("id"));
                        dealership.put("name",dr.getString("name"));
                        dealership.put("city",dr.getString("city"));
                        dealership.put("state",dr.getString("state"));
                        dealership.put("phone",dr.getString("phone"));
                        dealership.put("email",dr.getString("email"));
                        dealership.put("status",dr.getString("status"));
                        profile.put("dealership",dealership);
                    }
                }
            }
            send(x,200,Json.encode(profile));
        }
    }

    private static void catalog(HttpExchange x) throws Exception {
        try (Connection c = Database.connection()) {
            Map<String,Object> out = new LinkedHashMap<>();
            out.put("makes", AutoHubDao.query(c, "SELECT id,name FROM make ORDER BY name"));
            out.put("models", AutoHubDao.query(c, "SELECT m.id,m.name,m.make_id,m.body_type FROM model m ORDER BY m.name"));
            out.put("cities", AutoHubDao.query(c, "SELECT DISTINCT city FROM dealership WHERE status='ACTIVE' ORDER BY city"));
            out.put("bodyTypes", List.of("SEDAN","HATCHBACK","SUV","MUV","COUPE","CONVERTIBLE","PICKUP","VAN"));
            out.put("fuels", List.of("PETROL","DIESEL","CNG","ELECTRIC","HYBRID"));
            out.put("transmissions", List.of("MANUAL","AUTOMATIC"));
            out.put("colors", AutoHubDao.query(c, "SELECT DISTINCT color FROM car_configuration ORDER BY color"));
            send(x, 200, Json.encode(out));
        }
    }

    private static void searchCars(HttpExchange x, Map<String,String> p) throws Exception {
        try (Connection c = Database.connection();
             CallableStatement s = c.prepareCall("{call sp_search_cars(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)}")) {
            try {
                AutoHubDao.setNullableInt(s,1,p.get("makeId")); AutoHubDao.setNullableInt(s,2,p.get("modelId"));
                s.setString(3,p.get("bodyType")); AutoHubDao.setNullableDecimal(s,4,p.get("minPrice"));
                AutoHubDao.setNullableDecimal(s,5,p.get("maxPrice")); AutoHubDao.setNullableInt(s,6,p.get("minYear"));
                AutoHubDao.setNullableInt(s,7,p.get("maxYear")); AutoHubDao.setNullableInt(s,8,p.get("maxMileage"));
                s.setString(9,p.get("fuel")); s.setString(10,p.get("transmission"));
                s.setString(11,p.get("color")); s.setString(12,p.get("city"));
                s.setString(13,p.get("keyword")); s.setString(14,p.get("sort"));
                AutoHubDao.setNullableInt(s,15,p.get("page")); AutoHubDao.setNullableInt(s,16,p.get("pageSize"));
            } catch (NumberFormatException e) {
                throw bad(400, "Invalid numeric filter parameter");
            }
            s.registerOutParameter(17,Types.INTEGER);
            boolean has = s.execute();
            List<Map<String,Object>> cards = new ArrayList<>();
            if (has) cards = AutoHubDao.rows(s.getResultSet());
            send(x,200,Json.encode(Map.of("items",cards,"total",s.getInt(17))));
        }
    }

    private static void configurationCars(HttpExchange x, String id, Map<String,String> p) throws Exception {
        int configId = parsePathId(id, "Configuration ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_get_configuration_cars(?,?,?,?,?,?,?)}")) {
            s.setInt(1,configId);
            try {
                AutoHubDao.setNullableDecimal(s,2,p.get("minPrice"));
                AutoHubDao.setNullableDecimal(s,3,p.get("maxPrice")); AutoHubDao.setNullableInt(s,4,p.get("maxMileage"));
            } catch (NumberFormatException e) {
                throw bad(400, "Invalid numeric filter parameter");
            }
            s.setString(5,p.get("city")); s.setString(6,p.get("keyword"));
            Session session=SESSIONS.get(bearer(x));
            if(session!=null&&"CUSTOMER".equals(session.role())) s.setInt(7,session.userId());
            else s.setNull(7,Types.INTEGER);
            s.execute();
            send(x,200,Json.encode(AutoHubDao.rows(s.getResultSet())));
        }
    }

    private static void wishlist(HttpExchange x) throws Exception {
        Session session=require(x,"CUSTOMER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT v.* FROM v_public_listing v JOIN wishlist w ON w.car_id=v.id WHERE w.customer_id=? ORDER BY v.id",
                session.userId())));
        }
    }

    private static void toggleWishlist(HttpExchange x,String carId) throws Exception {
        Session session=require(x,"CUSTOMER");
        int parsedCarId = parsePathId(carId, "Car ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_toggle_wishlist(?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,parsedCarId);
            s.registerOutParameter(3,Types.TINYINT); s.execute();
            send(x,200,Json.encode(Map.of("inWishlist",s.getInt(3)==1)));
        }
    }

    private static void submitEnquiry(HttpExchange x,JsonObject b) throws Exception {
        Session session=require(x,"CUSTOMER");
        int carId = requireInt(b, "carId", "Car ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_submit_enquiry(?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,carId);
            s.setString(3,Json.string(b,"message")); s.registerOutParameter(4,Types.INTEGER);
            s.execute(); send(x,201,Json.encode(Map.of("enquiryId",s.getInt(4))));
        }
    }

    private static void myEnquiries(HttpExchange x) throws Exception {
        Session session=require(x,"CUSTOMER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT e.*,mk.name AS make_name,m.name AS model_name,cfg.year,cfg.fuel,cfg.transmission,cfg.color," +
                "c.price,c.status AS car_status,d.name AS dealership_name," +
                "CASE WHEN e.status='ACCEPTED' THEN d.phone ELSE NULL END AS dealership_phone," +
                "CASE WHEN e.status='ACCEPTED' THEN d.email ELSE NULL END AS dealership_email,d.city " +
                "FROM enquiry e JOIN car c ON c.id=e.car_id " +
                "JOIN car_configuration cfg ON cfg.id=c.configuration_id " +
                "JOIN model m ON m.id=cfg.model_id JOIN make mk ON mk.id=m.make_id " +
                "JOIN dealership d ON d.id=c.dealership_id " +
                "WHERE e.customer_id=? ORDER BY e.updated_at DESC",
                session.userId())));
        }
    }

    private static void enquiryAction(HttpExchange x,String id,String action) throws Exception {
        Session session=require(x,null);
        int enquiryId = parsePathId(id, "Enquiry ID");
        if (action.equals("withdraw") || action.equals("reserve")) {
            requireRole(session,"CUSTOMER");
            try (Connection c=Database.connection();
                 CallableStatement s=c.prepareCall(action.equals("reserve")
                     ? "{call sp_create_reservation(?,?,?)}" : "{call sp_withdraw_enquiry(?,?)}")) {
                s.setInt(1,session.userId()); s.setInt(2,enquiryId);
                if(action.equals("reserve")) {
                    s.registerOutParameter(3,Types.INTEGER); s.execute();
                    send(x,201,Json.encode(Map.of("reservationId",s.getInt(3))));
                } else { s.execute(); send(x,200,Json.encode(Map.of("ok",true))); }
            }
            return;
        }
        requireRole(session,"DEALER");
        String proc=switch(action) {
            case "accept" -> "sp_accept_enquiry";
            case "decline" -> "sp_decline_enquiry";
            case "close" -> "sp_close_enquiry";
            case "grant-eligibility" -> "sp_grant_eligibility";
            case "revoke-eligibility" -> "sp_revoke_eligibility";
            default -> null;
        };
        if(proc==null) { send(x,404,Json.error("Route not found")); return; }
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call "+proc+"(?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,enquiryId); s.execute();
            send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void myReservations(HttpExchange x) throws Exception {
        Session session=require(x,"CUSTOMER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT r.*,mk.name AS make_name,m.name AS model_name,cfg.year,cfg.color," +
                "c.price,c.status AS car_status,d.name AS dealership_name," +
                "d.phone AS dealership_phone,d.email AS dealership_email,d.city " +
                "FROM reservation r JOIN car c ON c.id=r.car_id " +
                "JOIN car_configuration cfg ON cfg.id=c.configuration_id " +
                "JOIN model m ON m.id=cfg.model_id JOIN make mk ON mk.id=m.make_id " +
                "JOIN dealership d ON d.id=c.dealership_id " +
                "WHERE r.customer_id=? ORDER BY r.created_at DESC",
                session.userId())));
        }
    }

    private static void cancelReservation(HttpExchange x,String id) throws Exception {
        Session session=require(x,null);
        int resId = parsePathId(id, "Reservation ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_cancel_reservation(?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,resId);
            s.execute(); send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void dealerEnquiries(HttpExchange x) throws Exception {
        Session session=require(x,"DEALER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT e.*,u.full_name,u.email,u.phone,c.reg_number,c.configuration_id,c.status AS car_status," +
                "mk.name AS make_name,m.name AS model_name,cfg.year " +
                "FROM enquiry e JOIN user_account u ON u.id=e.customer_id " +
                "JOIN car c ON c.id=e.car_id " +
                "JOIN car_configuration cfg ON cfg.id=c.configuration_id " +
                "JOIN model m ON m.id=cfg.model_id JOIN make mk ON mk.id=m.make_id " +
                "WHERE c.dealership_id=? ORDER BY e.created_at DESC",
                session.dealershipId())));
        }
    }

    private static void dealerCars(HttpExchange x) throws Exception {
        Session session=require(x,"DEALER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT c.*,m.name AS model_name,mk.name AS make_name,cfg.model_id,cfg.year,cfg.fuel,cfg.transmission,cfg.color FROM car c JOIN car_configuration cfg ON cfg.id=c.configuration_id JOIN model m ON m.id=cfg.model_id JOIN make mk ON mk.id=m.make_id WHERE c.dealership_id=? ORDER BY c.id DESC",
                session.dealershipId())));
        }
    }

    private static void dealerReport(HttpExchange x) throws Exception {
        Session session=require(x,"DEALER");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_dealer_inventory_report(?,?,?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.registerOutParameter(2,Types.INTEGER);
            s.registerOutParameter(3,Types.DECIMAL); s.registerOutParameter(4,Types.DECIMAL);
            s.registerOutParameter(5,Types.INTEGER); s.registerOutParameter(6,Types.DECIMAL);
            s.execute();
            Map<String,Object> out=new LinkedHashMap<>();
            out.put("totalCars",s.getInt(2)); out.put("totalValue",s.getBigDecimal(3));
            out.put("avgAge",s.getBigDecimal(4)); out.put("soldCount",s.getInt(5));
            out.put("soldRevenue",s.getBigDecimal(6)); out.put("buckets",AutoHubDao.rows(s.getResultSet()));
            send(x,200,Json.encode(out));
        }
    }

    private static void dealerReservations(HttpExchange x) throws Exception {
        Session session=require(x,"DEALER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT r.*,mk.name AS make_name,m.name AS model_name,cfg.year,cfg.color,c.reg_number,c.status AS car_status," +
                "u.full_name,u.email,u.phone " +
                "FROM reservation r JOIN car c ON c.id=r.car_id " +
                "JOIN car_configuration cfg ON cfg.id=c.configuration_id " +
                "JOIN model m ON m.id=cfg.model_id JOIN make mk ON mk.id=m.make_id " +
                "JOIN user_account u ON u.id=r.customer_id " +
                "WHERE c.dealership_id=? ORDER BY r.created_at DESC",
                session.dealershipId())));
        }
    }

    private static void dealerOffers(HttpExchange x) throws Exception {
        Session session=require(x,"DEALER");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT o.*,r.reg_number,r.asking_price,r.status AS request_status," +
                "r.year,r.mileage,r.fuel,r.transmission,r.color,m.name AS model_name,mk.name AS make_name," +
                "CASE WHEN o.status IN ('ACCEPTED','CONFIRMED') THEN u.full_name ELSE NULL END AS customer_name," +
                "CASE WHEN o.status IN ('ACCEPTED','CONFIRMED') THEN u.phone ELSE NULL END AS customer_phone," +
                "CASE WHEN o.status IN ('ACCEPTED','CONFIRMED') THEN u.email ELSE NULL END AS customer_email " +
                "FROM offer o JOIN sell_request r ON r.id=o.request_id " +
                "JOIN model m ON m.id=r.model_id JOIN make mk ON mk.id=m.make_id " +
                "JOIN user_account u ON u.id=r.customer_id " +
                "WHERE o.dealership_id=? ORDER BY o.created_at DESC",
                session.dealershipId())));
        }
    }

    private static void addCar(HttpExchange x,JsonObject b) throws Exception {
        Session session=require(x,"DEALER");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_add_car(?,?,?,?,?,?,?,?,?,?,?,?)}")) {
            setCarParams(s,session.userId(),b); s.registerOutParameter(12,Types.INTEGER); s.execute();
            send(x,201,Json.encode(Map.of("carId",s.getInt(12))));
        }
    }

    private static void updateCar(HttpExchange x,String id,JsonObject b) throws Exception {
        Session session=require(x,"DEALER");
        int carId = parsePathId(id, "Car ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_update_car(?,?,?,?,?,?,?,?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,carId);
            setCarDetails(s,3,b); s.execute(); send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void removeCar(HttpExchange x,String id) throws Exception {
        Session session=require(x,"DEALER");
        int carId = parsePathId(id, "Car ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_dealer_remove_car(?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,carId); s.execute();
            send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void markSold(HttpExchange x,String id,JsonObject b) throws Exception {
        Session session=require(x,"DEALER");
        int carId = parsePathId(id, "Car ID");
        Integer buyerId = optionalInt(b, "buyerCustomerId", "Buyer customer ID");
        double soldPrice = requireDouble(b, "soldPrice", "Sold price");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_mark_car_sold(?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,carId);
            AutoHubDao.setNullableInt(s,3,buyerId==null?null:buyerId.toString());
            s.setBigDecimal(4,BigDecimal.valueOf(soldPrice));
            s.execute(); send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void postSellRequest(HttpExchange x,JsonObject b) throws Exception {
        Session session=require(x,"CUSTOMER");
        int modelId = requireInt(b, "modelId", "Model");
        String regNumber = requireString(b, "regNumber", "Registration number");
        int year = requireInt(b, "year", "Year");
        int mileage = requireInt(b, "mileage", "Mileage");
        String fuel = requireString(b, "fuel", "Fuel");
        String transmission = requireString(b, "transmission", "Transmission");
        String color = requireString(b, "color", "Color");
        double askingPrice = requireDouble(b, "askingPrice", "Asking price");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_post_sell_request(?,?,?,?,?,?,?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,modelId);
            s.setString(3,regNumber); s.setInt(4,year);
            s.setInt(5,mileage); s.setString(6,fuel);
            s.setString(7,transmission); s.setString(8,color);
            s.setBigDecimal(9,BigDecimal.valueOf(askingPrice));
            s.registerOutParameter(10,Types.INTEGER); s.execute();
            send(x,201,Json.encode(Map.of("requestId",s.getInt(10))));
        }
    }

    private static void sellRequests(HttpExchange x) throws Exception {
        Session session=require(x,null);
        try (Connection c=Database.connection()) {
            if ("DEALER".equals(session.role())) {
                String sql = "SELECT r.*,m.name AS model_name,mk.name AS make_name," +
                    "my.id AS my_offer_id,my.status AS my_offer_status," +
                    "my.amount AS my_offer_amount,my.listing_price AS my_listing_price," +
                    "EXISTS (SELECT 1 FROM offer o2 WHERE o2.request_id=r.id AND o2.status='ACCEPTED') AS has_accepted_offer " +
                    "FROM sell_request r JOIN model m ON m.id=r.model_id JOIN make mk ON mk.id=m.make_id " +
                    "LEFT JOIN offer my ON my.request_id=r.id AND my.dealership_id=? " +
                    "WHERE r.status='OPEN' ORDER BY r.created_at DESC";
                send(x,200,Json.encode(AutoHubDao.query(c,sql,session.dealershipId())));
            } else {
                String sql = "SELECT r.*,m.name AS model_name,mk.name AS make_name," +
                    "(SELECT COUNT(*) FROM offer o WHERE o.request_id=r.id) AS offer_count," +
                    "(SELECT COUNT(*) FROM offer o WHERE o.request_id=r.id AND o.status='PENDING') AS pending_offer_count," +
                    "EXISTS (SELECT 1 FROM offer o WHERE o.request_id=r.id AND o.status='ACCEPTED') AS has_accepted_offer " +
                    "FROM sell_request r JOIN model m ON m.id=r.model_id JOIN make mk ON mk.id=m.make_id " +
                    "WHERE r.customer_id=? ORDER BY r.created_at DESC";
                send(x,200,Json.encode(AutoHubDao.query(c,sql,session.userId())));
            }
        }
    }

    private static void requestOffers(HttpExchange x,String requestId) throws Exception {
        Session session=require(x,"CUSTOMER");
        int parsedRequestId = parsePathId(requestId, "Request ID");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,
                "SELECT o.*,d.name AS dealership_name,d.city AS dealership_city,d.state AS dealership_state," +
                "r.status AS request_status," +
                "CASE WHEN o.status IN ('ACCEPTED','CONFIRMED') THEN d.phone ELSE NULL END AS dealership_phone," +
                "CASE WHEN o.status IN ('ACCEPTED','CONFIRMED') THEN d.email ELSE NULL END AS dealership_email " +
                "FROM offer o JOIN sell_request r ON r.id=o.request_id JOIN dealership d ON d.id=o.dealership_id " +
                "WHERE r.id=? AND r.customer_id=? ORDER BY o.created_at DESC",
                parsedRequestId,session.userId())));
        }
    }

    private static void sellRequestAction(HttpExchange x,String id,String action) throws Exception {
        Session session=require(x,"CUSTOMER");
        if (!action.equals("cancel")) { send(x,404,Json.error("Route not found")); return; }
        int requestId = parsePathId(id, "Request ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_cancel_sell_request(?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,requestId); s.execute();
            send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void submitOffer(HttpExchange x,String id,JsonObject b) throws Exception {
        Session session=require(x,"DEALER");
        int requestId = parsePathId(id, "Request ID");
        double amount = requireDouble(b, "amount", "Offer amount");
        double listingPrice = requireDouble(b, "listingPrice", "Listing price");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_submit_offer(?,?,?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,requestId);
            s.setBigDecimal(3,BigDecimal.valueOf(amount));
            s.setBigDecimal(4,BigDecimal.valueOf(listingPrice));
            s.setString(5,Json.string(b,"message")); s.registerOutParameter(6,Types.INTEGER);
            s.execute(); send(x,201,Json.encode(Map.of("offerId",s.getInt(6))));
        }
    }

    private static void offerAction(HttpExchange x,String id,String action) throws Exception {
        Session session=require(x,null);
        int offerId = parsePathId(id, "Offer ID");
        if (action.equals("withdraw")) {
            requireRole(session,"DEALER");
            try (Connection c=Database.connection();
                 CallableStatement s=c.prepareCall("{call sp_withdraw_offer(?,?)}")) {
                s.setInt(1,session.userId()); s.setInt(2,offerId); s.execute();
                send(x,200,Json.encode(Map.of("ok",true)));
            }
        } else if (action.equals("confirm")) {
            requireRole(session,"DEALER");
            try (Connection c=Database.connection();
                 CallableStatement s=c.prepareCall("{call sp_confirm_offer(?,?,?)}")) {
                s.setInt(1,session.userId()); s.setInt(2,offerId);
                s.registerOutParameter(3,Types.INTEGER); s.execute();
                send(x,200,Json.encode(Map.of("carId",s.getInt(3))));
            }
        } else if (action.equals("accept")) {
            requireRole(session,"CUSTOMER");
            try (Connection c=Database.connection();
                 CallableStatement s=c.prepareCall("{call sp_accept_offer(?,?)}")) {
                s.setInt(1,session.userId()); s.setInt(2,offerId); s.execute();
                send(x,200,Json.encode(Map.of("ok",true)));
            }
        } else if (action.equals("cancel-acceptance")) {
            requireRole(session,"CUSTOMER");
            try (Connection c=Database.connection();
                 CallableStatement s=c.prepareCall("{call sp_cancel_offer_acceptance(?,?)}")) {
                s.setInt(1,session.userId()); s.setInt(2,offerId); s.execute();
                send(x,200,Json.encode(Map.of("ok",true)));
            }
        } else send(x,404,Json.error("Route not found"));
    }

    private void createDealership(HttpExchange x,JsonObject b) throws Exception {
        require(x,"ADMIN");
        String name = requireString(b, "name", "Dealership name");
        String city = requireString(b, "city", "City");
        String state = requireString(b, "state", "State");
        String phone = requireString(b, "phone", "Phone");
        String email = requireString(b, "email", "Dealership email");
        String dealerEmail = requireString(b, "dealerEmail", "Dealer login email");
        String tempPassword = requireString(b, "tempPassword", "Temporary password");
        String dealerName = requireString(b, "dealerName", "Dealer name");
        if (!phone.matches("^[0-9+ -]{7,15}$")) {
            throw bad(400, "Phone must be 7 to 15 digits");
        }
        if (!email.matches("^[^@ ]+@[^@ ]+\\.[^@ ]+$") || email.length() > 100) {
            throw bad(400, "A valid dealership email address is required");
        }
        if (!dealerEmail.matches("^[^@ ]+@[^@ ]+\\.[^@ ]+$") || dealerEmail.length() > 100) {
            throw bad(400, "A valid dealer email address is required");
        }
        CreateDealershipRequest request = new CreateDealershipRequest(
            name, city, state, phone, email, dealerEmail, tempPassword, dealerName);
        CreateDealershipCommand command = new CreateDealershipCommand(
            request.name(),
            request.city(),
            request.state(),
            request.phone(),
            request.email(),
            request.dealerEmail(),
            request.tempPassword(),
            request.dealerName());
        int dealershipId = dealershipService.create(command);
        send(x,201,Json.encode(new CreateDealershipResponse(dealershipId)));
    }

    private static void dealerships(HttpExchange x) throws Exception {
        require(x,"ADMIN");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,"SELECT * FROM dealership ORDER BY id")));
        }
    }

    private static void dealershipAction(HttpExchange x,String id,String action) throws Exception {
        Session session=require(x,"ADMIN");
        int dealershipId = parsePathId(id, "Dealership ID");
        String proc=action.equals("suspend")?"sp_suspend_dealership":action.equals("reinstate")?"sp_reinstate_dealership":null;
        if (proc==null) { send(x,404,Json.error("Route not found")); return; }
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall(action.equals("suspend")
                 ? "{call sp_suspend_dealership(?,?,?,?,?)}" : "{call sp_reinstate_dealership(?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,dealershipId);
            if (action.equals("suspend")) {
                s.registerOutParameter(3,Types.INTEGER); s.registerOutParameter(4,Types.INTEGER);
                s.registerOutParameter(5,Types.INTEGER); s.execute();
                SESSIONS.invalidateDealershipSessions(dealershipId);
            } else s.execute();
            send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void adminRemoveCar(HttpExchange x,String id,JsonObject b) throws Exception {
        Session session=require(x,"ADMIN");
        int carId = parsePathId(id, "Car ID");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_admin_remove_car(?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,carId);
            s.setString(3,Json.string(b,"reason")); s.execute();
            send(x,200,Json.encode(Map.of("ok",true)));
        }
    }

    private static void expireBuying(HttpExchange x,JsonObject b) throws Exception {
        Session session=require(x,"ADMIN");
        Integer inactiveDays = optionalInt(b, "inactiveDays", "Inactive days");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_expire_buying_items(?,?,?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,inactiveDays==null?14:inactiveDays);
            s.registerOutParameter(3,Types.INTEGER); s.registerOutParameter(4,Types.INTEGER);
            s.registerOutParameter(5,Types.INTEGER); s.execute();
            send(x,200,Json.encode(Map.of("eligibilitiesExpired",s.getInt(3),
                "reservationsExpired",s.getInt(4),"enquiriesInactive",s.getInt(5))));
        }
    }

    private static void expireRequests(HttpExchange x,JsonObject b) throws Exception {
        Session session=require(x,"ADMIN");
        Integer days = optionalInt(b, "days", "Days");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_expire_old_requests(?,?,?)}")) {
            s.setInt(1,session.userId()); s.setInt(2,days==null?30:days);
            s.registerOutParameter(3,Types.INTEGER); s.execute();
            send(x,200,Json.encode(Map.of("expired",s.getInt(3))));
        }
    }

    private static void adminStats(HttpExchange x) throws Exception {
        Session session=require(x,"ADMIN");
        try (Connection c=Database.connection();
             CallableStatement s=c.prepareCall("{call sp_platform_stats(?,?,?,?,?,?,?,?,?,?,?)}")) {
            s.setInt(1,session.userId());
            for(int i=2;i<=11;i++) s.registerOutParameter(i,i==8?Types.DECIMAL:Types.INTEGER);
            s.execute();
            Map<String,Object> out=new LinkedHashMap<>();
            out.put("dealerships",s.getInt(2)); out.put("activeDealerships",s.getInt(3));
            out.put("customers",s.getInt(4)); out.put("availableCars",s.getInt(5));
            out.put("reservedCars",s.getInt(6)); out.put("soldCars",s.getInt(7));
            out.put("soldRevenue",s.getBigDecimal(8)); out.put("openRequests",s.getInt(9));
            out.put("pendingEnquiries",s.getInt(10)); out.put("activeReservations",s.getInt(11));
            out.put("topDealerships",AutoHubDao.rows(s.getResultSet()));
            send(x,200,Json.encode(out));
        }
    }

    private static void activityLog(HttpExchange x) throws Exception {
        require(x,"ADMIN");
        try (Connection c=Database.connection()) {
            send(x,200,Json.encode(AutoHubDao.query(c,"SELECT * FROM activity_log ORDER BY logged_at DESC LIMIT 200")));
        }
    }

    private static void setCarParams(CallableStatement s,int userId,JsonObject b) throws Exception {
        String regNumber = requireString(b, "regNumber", "Registration number");
        s.setInt(1,userId); s.setString(2,regNumber);
        setCarDetails(s,3,b);
    }

    private static void setCarDetails(CallableStatement s,int index,JsonObject b) throws Exception {
        int modelId = requireInt(b, "modelId", "Model");
        int year = requireInt(b, "year", "Year");
        int mileage = requireInt(b, "mileage", "Mileage");
        double price = requireDouble(b, "price", "Price");
        String fuel = requireString(b, "fuel", "Fuel");
        String transmission = requireString(b, "transmission", "Transmission");
        String color = requireString(b, "color", "Color");
        s.setInt(index,modelId); s.setInt(index+1,year);
        s.setInt(index+2,mileage); s.setBigDecimal(index+3,BigDecimal.valueOf(price));
        s.setString(index+4,fuel); s.setString(index+5,transmission);
        s.setString(index+6,color); s.setString(index+7,Json.string(b,"description"));
        s.setString(index+8,Json.string(b,"imageUrl"));
    }

    private static String requireString(JsonObject b, String key, String label) throws Exception {
        String value = Json.string(b, key);
        if (value == null || value.isBlank()) {
            throw bad(400, label + " is required");
        }
        return value.trim();
    }

    private static int requireInt(JsonObject b, String key, String label) throws Exception {
        try {
            Integer value = Json.integer(b, key);
            if (value == null) throw bad(400, label + " is required");
            return value;
        } catch (NumberFormatException | UnsupportedOperationException e) {
            throw bad(400, label + " must be a whole number");
        }
    }

    private static Integer optionalInt(JsonObject b, String key, String label) throws Exception {
        try {
            return Json.integer(b, key);
        } catch (NumberFormatException | UnsupportedOperationException e) {
            throw bad(400, label + " must be a whole number");
        }
    }

    private static double requireDouble(JsonObject b, String key, String label) throws Exception {
        try {
            Double value = Json.decimal(b, key);
            if (value == null) throw bad(400, label + " is required");
            return value;
        } catch (NumberFormatException | UnsupportedOperationException e) {
            throw bad(400, label + " must be a valid number");
        }
    }

    private static int parsePathId(String raw, String label) throws Exception {
        try {
            return Integer.parseInt(raw);
        } catch (NumberFormatException e) {
            throw bad(400, label + " is invalid");
        }
    }

    private static Session require(HttpExchange x,String role) throws Exception {
        Session s=SESSIONS.get(bearer(x));
        if(s==null) throw bad(401,"Authentication required");
        if(role!=null) requireRole(s,role);
        return s;
    }

    private static void requireRole(Session s,String role) throws Exception {
        if(!s.role().equals(role)) throw bad(403,"Only "+role.toLowerCase()+" accounts can do this");
    }

    private static String bearer(HttpExchange x) {
        String h=x.getRequestHeaders().getFirst("Authorization");
        return h!=null&&h.startsWith("Bearer ") ? h.substring(7) : null;
    }

    private static Exception bad(int status,String message) {
        return new ApiException(status,message);
    }

    private static void send(HttpExchange x,int status,String body) throws IOException {
        byte[] bytes=body.getBytes(StandardCharsets.UTF_8);
        x.sendResponseHeaders(status,bytes.length);
        try (OutputStream out=x.getResponseBody()) {
            out.write(bytes);
        }
    }

    private static JsonObject body(HttpExchange x) throws Exception {
        try(InputStream in=x.getRequestBody()) {
            byte[] bytes=in.readAllBytes();
            if(bytes.length==0) return new JsonObject();
            return Json.object(new String(bytes,StandardCharsets.UTF_8));
        } catch (JsonSyntaxException | IllegalStateException e) {
            throw bad(400, "Invalid JSON request body");
        }
    }

    private static Map<String,String> queryParams(String raw) {
        Map<String,String> out=new HashMap<>();
        if(raw==null)return out;
        for(String part:raw.split("&")) {
            String[] pair=part.split("=",2);
            if(pair.length==2) out.put(pair[0],URLDecoder.decode(pair[1],StandardCharsets.UTF_8));
        }
        return out;
    }

    private static Matcher match(String regex,String path) {
        return Pattern.compile(regex).matcher(path);
    }

}
