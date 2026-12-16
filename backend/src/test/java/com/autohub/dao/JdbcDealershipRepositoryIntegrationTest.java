package com.autohub.dao;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import com.autohub.domain.UserRole;
import com.autohub.service.CreateDealershipCommand;
import com.autohub.service.DealershipService;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.UUID;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.Test;

class JdbcDealershipRepositoryIntegrationTest {
    @Test
    void persistsDealershipAndDealerAndRollsBackPartialCreation() throws Exception {
        Assumptions.assumeTrue(
            "true".equalsIgnoreCase(System.getenv("AUTOHUB_RUN_MYSQL_INTEGRATION_TESTS")),
            "Set AUTOHUB_RUN_MYSQL_INTEGRATION_TESTS=true to run against a test database");
        String url = requiredEnvironment("AUTOHUB_TEST_JDBC_URL");
        String user = requiredEnvironment("AUTOHUB_TEST_DB_USER");
        String password = requiredEnvironment("AUTOHUB_TEST_DB_PASSWORD");
        ConnectionProvider connections = () -> DriverManager.getConnection(url, user, password);
        DealershipService service = new DealershipService(
            new JdbcDealershipRepository(), new JdbcTransactionManager(connections));

        String suffix = UUID.randomUUID().toString().replace("-", "");
        String dealershipEmail = suffix + "@dealership.test";
        String dealerEmail = suffix + "@dealer.test";
        String duplicateDealershipEmail = "second-" + suffix + "@dealership.test";
        try {
            int dealershipId = service.create(command(
                "First " + suffix, dealershipEmail, dealerEmail));
            try (Connection connection = connections.open();
                 PreparedStatement statement = connection.prepareStatement(
                     "SELECT u.role,u.dealership_id FROM dealership d " +
                         "JOIN user_account u ON u.dealership_id=d.id WHERE d.id=?")) {
                statement.setInt(1, dealershipId);
                try (ResultSet result = statement.executeQuery()) {
                    if (!result.next()) {
                        throw new AssertionError("Expected dealership and dealer account rows");
                    }
                    assertEquals(UserRole.DEALER.name(), result.getString("role"));
                    assertEquals(dealershipId, result.getInt("dealership_id"));
                }
            }

            assertThrows(SQLException.class, () -> service.create(command(
                "Second " + suffix, duplicateDealershipEmail, dealerEmail)));
            try (Connection connection = connections.open();
                 PreparedStatement statement = connection.prepareStatement(
                     "SELECT COUNT(*) FROM dealership WHERE email=?")) {
                statement.setString(1, duplicateDealershipEmail);
                try (ResultSet result = statement.executeQuery()) {
                    result.next();
                    assertEquals(0, result.getInt(1), "failed dealer insert must roll back dealership");
                }
            }
        } finally {
            try (Connection connection = connections.open();
                 PreparedStatement users = connection.prepareStatement(
                     "DELETE FROM user_account WHERE email=? OR email=?");
                 PreparedStatement dealerships = connection.prepareStatement(
                     "DELETE FROM dealership WHERE email=? OR email=?")) {
                users.setString(1, dealerEmail);
                users.setString(2, "second-" + suffix + "@dealer.test");
                users.executeUpdate();
                dealerships.setString(1, dealershipEmail);
                dealerships.setString(2, duplicateDealershipEmail);
                dealerships.executeUpdate();
            }
        }
    }

    private static CreateDealershipCommand command(
        String name, String email, String dealerEmail) {
        return new CreateDealershipCommand(
            name, "Pune", "Maharashtra", "9876543210", email, dealerEmail,
            "temporary-secret", "Integration Dealer");
    }

    private static String requiredEnvironment(String name) {
        String value = System.getenv(name);
        Assumptions.assumeTrue(value != null && !value.isBlank(), name + " must be set");
        return value;
    }
}
