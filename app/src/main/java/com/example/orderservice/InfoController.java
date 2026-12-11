package com.example.orderservice;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
public class InfoController {

    @Value("${app.message}")
    private String message;

    @GetMapping("/api/info")
    public Map<String, String> info() {
        return Map.of(
                "service", "order-service",
                "message", message);
    }
}
