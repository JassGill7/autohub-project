package com.autohub.service;

import com.autohub.util.PasswordHasher;

public final class DealershipService {
    private final DealershipRepository dealerships;
    private final TransactionManager transactions;

    public DealershipService(DealershipRepository dealerships, TransactionManager transactions) {
        this.dealerships = dealerships;
        this.transactions = transactions;
    }

    public int create(CreateDealershipCommand command) throws Exception {
        String passwordHash = PasswordHasher.hash(command.tempPassword());
        return transactions.inTransaction(
            connection -> dealerships.create(connection, command, passwordHash));
    }
}
