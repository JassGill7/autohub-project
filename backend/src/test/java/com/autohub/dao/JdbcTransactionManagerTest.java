package com.autohub.dao;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.jupiter.api.Test;

class JdbcTransactionManagerTest {
    @Test
    void commitsSuccessfulWorkAndClosesConnection() throws Exception {
        ConnectionState state = new ConnectionState();
        JdbcTransactionManager transactions = new JdbcTransactionManager(() -> state.connection);

        String result = transactions.inTransaction(connection -> {
            assertSame(state.connection, connection);
            return "created";
        });

        assertEquals("created", result);
        assertTrue(state.committed.get());
        assertFalse(state.rolledBack.get());
        assertTrue(state.closed.get());
    }

    @Test
    void rollsBackFailedWorkAndPropagatesTheFailure() {
        ConnectionState state = new ConnectionState();
        JdbcTransactionManager transactions = new JdbcTransactionManager(() -> state.connection);
        IllegalStateException failure = new IllegalStateException("repository failed");

        IllegalStateException thrown = assertThrows(IllegalStateException.class,
            () -> transactions.inTransaction(connection -> {
                throw failure;
            }));

        assertSame(failure, thrown);
        assertTrue(state.rolledBack.get());
        assertFalse(state.committed.get());
        assertTrue(state.closed.get());
    }

    private static final class ConnectionState {
        private final AtomicBoolean committed = new AtomicBoolean();
        private final AtomicBoolean rolledBack = new AtomicBoolean();
        private final AtomicBoolean closed = new AtomicBoolean();
        private final Connection connection = (Connection) Proxy.newProxyInstance(
            Connection.class.getClassLoader(),
            new Class<?>[] {Connection.class},
            (proxy, method, args) -> switch (method.getName()) {
                case "setAutoCommit", "close" -> {
                    if (method.getName().equals("close")) {
                        closed.set(true);
                    }
                    yield null;
                }
                case "commit" -> {
                    committed.set(true);
                    yield null;
                }
                case "rollback" -> {
                    rolledBack.set(true);
                    yield null;
                }
                case "isClosed" -> closed.get();
                case "toString" -> "TestConnection";
                default -> throw new UnsupportedOperationException(method.getName());
            });
    }
}
