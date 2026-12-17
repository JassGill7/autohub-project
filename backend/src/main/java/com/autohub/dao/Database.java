package com.autohub.dao;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;

public final class Database {
    private static final String URL = "jdbc:mysql://localhost:3306/autohub";
    private static final String USER = "autohub_dev";
    private static final String PASSWORD = "password@123";

    private Database() {}

    public static Connection connection() throws SQLException {
        return DriverManager.getConnection(URL, USER, PASSWORD);
    }

    public static int httpStatus(SQLException e) {
        if ("45000".equals(e.getSQLState())) {
            return switch (e.getErrorCode()) {
                case 52001 -> 400;
                case 52002 -> 404;
                case 52003 -> 403;
                case 52004 -> 409;
                default -> 400;
            };
        }
        return switch (e.getErrorCode()) {
            case 1062 -> 409;
            case 1048, 1264, 1406, 3819 -> 400;
            default -> 500;
        };
    }

    public static String message(SQLException e) {
        if (e.getErrorCode() == 1062 && e.getMessage() != null && e.getMessage().contains("uq_user_email")) {
            return "This email is already registered";
        }
        return e.getMessage() == null || e.getMessage().isBlank()
            ? "Database error" : e.getMessage();
    }
}
