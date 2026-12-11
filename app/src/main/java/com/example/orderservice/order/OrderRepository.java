package com.example.orderservice.order;

import org.springframework.data.jpa.repository.JpaRepository;

/**
 * PostgreSQL-backed order repository (Spring Data JPA). Replaces the demo's
 * in-memory store so order data survives pod restarts and is shared by all replicas.
 */
public interface OrderRepository extends JpaRepository<OrderEntity, String> {
}
