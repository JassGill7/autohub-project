package com.autohub.api.dto;

public record CreateDealershipRequest(
    String name,
    String city,
    String state,
    String phone,
    String email,
    String dealerEmail,
    String tempPassword,
    String dealerName
) {}
