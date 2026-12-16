package com.autohub.dao;

import com.autohub.domain.DealershipStatus;
import com.autohub.domain.UserRole;
import com.autohub.service.CreateDealershipCommand;
import com.autohub.service.DealershipRepository;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;

public final class JdbcDealershipRepository implements DealershipRepository {
    @Override
    public int create(Connection connection, CreateDealershipCommand command, String passwordHash)
        throws SQLException {
        int dealershipId;
        try (PreparedStatement dealership = connection.prepareStatement(
                 "INSERT INTO dealership(name,city,state,phone,email,status) VALUES(?,?,?,?,?,?)",
                 PreparedStatement.RETURN_GENERATED_KEYS)) {
            dealership.setString(1, command.name());
            dealership.setString(2, command.city());
            dealership.setString(3, command.state());
            dealership.setString(4, command.phone());
            dealership.setString(5, command.email());
            dealership.setString(6, DealershipStatus.ACTIVE.name());
            dealership.executeUpdate();

            try (ResultSet keys = dealership.getGeneratedKeys()) {
                if (!keys.next()) {
                    throw new SQLException("Creating dealership did not return an ID");
                }
                dealershipId = keys.getInt(1);
            }
        }

        try (PreparedStatement dealer = connection.prepareStatement(
                 "INSERT INTO user_account(email,password_hash,full_name,phone,role,dealership_id) " +
                     "VALUES(?,?,?,?,?,?)")) {
            dealer.setString(1, command.dealerEmail());
            dealer.setString(2, passwordHash);
            dealer.setString(3, command.dealerName());
            dealer.setString(4, command.phone());
            dealer.setString(5, UserRole.DEALER.name());
            dealer.setInt(6, dealershipId);
            dealer.executeUpdate();
        }
        return dealershipId;
    }
}
