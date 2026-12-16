package com.autohub;

import com.autohub.api.ApiHandler;
import com.autohub.dao.Database;
import com.autohub.dao.JdbcDealershipRepository;
import com.autohub.dao.JdbcTransactionManager;
import com.autohub.service.DealershipService;
import java.io.IOException;
import java.net.InetSocketAddress;

public final class HttpServer {
    private HttpServer() {}

    public static void start(int port) throws IOException {
        com.sun.net.httpserver.HttpServer server =
            com.sun.net.httpserver.HttpServer.create(new InetSocketAddress(port), 0);
        ApiHandler apiHandler = new ApiHandler(new DealershipService(
            new JdbcDealershipRepository(),
            new JdbcTransactionManager(Database::connection)));
        server.createContext("/api", apiHandler);
        server.setExecutor(null);
        server.start();
        System.out.println("AutoHub API listening on http://localhost:" + port);
    }
}
