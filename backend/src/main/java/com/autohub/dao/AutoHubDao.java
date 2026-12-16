package com.autohub.dao;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public final class AutoHubDao {
    private AutoHubDao() {}

    public static List<Map<String, Object>> query(Connection connection, String sql, Object... args)
        throws SQLException {
        try (PreparedStatement statement = connection.prepareStatement(sql)) {
            for (int i = 0; i < args.length; i++) {
                statement.setObject(i + 1, args[i]);
            }
            return rows(statement.executeQuery());
        }
    }

    public static List<Map<String, Object>> rows(ResultSet resultSet) throws SQLException {
        List<Map<String, Object>> rows = new ArrayList<>();
        ResultSetMetaData metadata = resultSet.getMetaData();
        while (resultSet.next()) {
            Map<String, Object> row = new LinkedHashMap<>();
            for (int i = 1; i <= metadata.getColumnCount(); i++) {
                row.put(metadata.getColumnLabel(i), resultSet.getObject(i));
            }
            rows.add(row);
        }
        return rows;
    }

    public static void setNullableInt(CallableStatement statement, int index, String value)
        throws SQLException {
        if (value == null || value.isBlank()) {
            statement.setNull(index, Types.INTEGER);
        } else {
            statement.setInt(index, Integer.parseInt(value));
        }
    }

    public static void setNullableDecimal(CallableStatement statement, int index, String value)
        throws SQLException {
        if (value == null || value.isBlank()) {
            statement.setNull(index, Types.DECIMAL);
        } else {
            statement.setBigDecimal(index, new BigDecimal(value));
        }
    }
}
