package com.autohub.dao;

import com.autohub.service.TransactionManager;
import java.sql.Connection;
import java.sql.SQLException;

public final class JdbcTransactionManager implements TransactionManager {
    private final ConnectionProvider connections;

    public JdbcTransactionManager(ConnectionProvider connections) {
        this.connections = connections;
    }

    @Override
    public <T> T inTransaction(Work<T> work) throws Exception {
        try (Connection connection = connections.open()) {
            connection.setAutoCommit(false);
            try {
                T result = work.execute(connection);
                connection.commit();
                return result;
            } catch (Exception failure) {
                try {
                    connection.rollback();
                } catch (SQLException rollbackFailure) {
                    failure.addSuppressed(rollbackFailure);
                }
                throw failure;
            }
        }
    }
}
