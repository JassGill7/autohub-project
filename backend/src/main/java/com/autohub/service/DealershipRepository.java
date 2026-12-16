package com.autohub.service;

import java.sql.Connection;
import java.sql.SQLException;

public interface DealershipRepository {
    int create(Connection connection, CreateDealershipCommand command, String passwordHash)
        throws SQLException;
}
