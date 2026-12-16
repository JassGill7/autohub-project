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
        if (e.getSQLState() != null && e.getSQLState().equals("45000")) {
            return switch (e.getErrorCode()) {
                case 52001 -> 400;
                case 52002 -> 404;
                case 52003 -> 403;
                case 52004 -> 409;
                default -> 400;
            };
        }
        return 500;
    }

    public static String message(SQLException e) {
        return e.getMessage() == null || e.getMessage().isBlank()
            ? "Database error" : e.getMessage();
    }
}
