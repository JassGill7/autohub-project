package com.autohub.service;

public record CreateDealershipCommand(
    String name,
    String city,
    String state,
    String phone,
    String email,
    String dealerEmail,
    String tempPassword,
    String dealerName
) {}
