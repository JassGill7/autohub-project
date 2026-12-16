package com.autohub.service;

import java.sql.Connection;

public interface TransactionManager {
    <T> T inTransaction(Work<T> work) throws Exception;

    @FunctionalInterface
    interface Work<T> {
        T execute(Connection connection) throws Exception;
    }
}
