package com.autohub.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.autohub.util.PasswordHasher;
import org.junit.jupiter.api.Test;

class DealershipServiceTest {
    @Test
    void createsDealershipWithinTransactionAndHashesTemporaryPassword() throws Exception {
        boolean[] transactionStarted = {false};
        String[] receivedHash = {null};
        CreateDealershipCommand command = new CreateDealershipCommand(
            "North Motors", "Pune", "Maharashtra", "9876543210", "north@example.com",
            "dealer@example.com", "temporary-secret", "North Dealer");

        TransactionManager transactions = new TransactionManager() {
            @Override
            public <T> T inTransaction(Work<T> work) throws Exception {
                transactionStarted[0] = true;
                return work.execute(null);
            }
        };
        DealershipRepository repository = (connection, receivedCommand, passwordHash) -> {
            assertEquals(command, receivedCommand);
            receivedHash[0] = passwordHash;
            return 42;
        };

        int dealershipId = new DealershipService(repository, transactions).create(command);

        assertTrue(transactionStarted[0]);
        assertEquals(PasswordHasher.hash("temporary-secret"), receivedHash[0]);
        assertEquals(42, dealershipId);
    }
}
