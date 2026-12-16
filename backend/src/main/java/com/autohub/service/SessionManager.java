package com.autohub.service;

import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

public final class SessionManager {
    public record Session(int userId, String role, Integer dealershipId) {}
    private final Map<String, Session> sessions = new ConcurrentHashMap<>();

    public String create(int userId, String role, Integer dealershipId) {
        String token = UUID.randomUUID().toString();
        sessions.put(token, new Session(userId, role, dealershipId));
        return token;
    }

    public Session get(String token) {
        return token == null ? null : sessions.get(token);
    }

    public void invalidate(String token) {
        if (token != null) sessions.remove(token);
    }

    public void invalidateDealershipSessions(int dealershipId) {
        sessions.entrySet().removeIf(e ->
            e.getValue().dealershipId() != null &&
            e.getValue().dealershipId() == dealershipId);
    }
}
