package com.opensensemap.edu.controller;

import com.opensensemap.edu.model.entity.EduUser;
import com.opensensemap.edu.repository.EduUserRepository;
import com.opensensemap.edu.service.QueryExecutionService;
import lombok.Data;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

/**
 * QueryController - REST API for executing SQL queries
 *
 * Endpoints:
 * POST /api/query/execute - Execute a SQL query
 * POST /api/query/test - Execute a query without tracking (for playground)
 */
@RestController
@RequestMapping("/api/query")
@CrossOrigin(origins = "*")
public class QueryController {

    private final QueryExecutionService queryExecutionService;
    private final EduUserRepository userRepository;

    public QueryController(QueryExecutionService queryExecutionService, EduUserRepository userRepository) {
        this.queryExecutionService = queryExecutionService;
        this.userRepository = userRepository;
    }

    /**
     * Execute a SQL query
     *
     * @param request Query request containing SQL and task info
     * @param authentication Logged-in user, or null for anonymous visitors
     * @return Query execution result with data and feedback
     */
    @PostMapping("/execute")
    public ResponseEntity<?> executeQuery(@RequestBody QueryRequest request, Authentication authentication) {

        // Validate request
        if (request.getQuery() == null || request.getQuery().trim().isEmpty()) {
            return ResponseEntity.badRequest().body(
                    new ErrorResponse("Query text is required")
            );
        }

        try {
            // Progress is only saved for logged-in users. The user always comes from
            // the login session, never from the request, so it cannot be faked.
            Long userId = authentication == null ? null
                    : userRepository.findByUsername(authentication.getName())
                            .map(EduUser::getId).orElse(null);

            QueryExecutionService.QueryExecutionResult result =
                    queryExecutionService.executeQuery(
                            userId,
                            request.getTaskId(),
                            request.getQuery()
                    );

            return ResponseEntity.ok(result);

        } catch (Exception e) {
            return ResponseEntity.internalServerError().body(
                    new ErrorResponse("Query execution failed: " + e.getMessage())
            );
        }
    }

    /**
     * Test endpoint - execute query without task validation (for SQL playground)
     */
    @PostMapping("/test")
    public ResponseEntity<?> testQuery(@RequestBody QueryRequest request) {

        if (request.getQuery() == null || request.getQuery().trim().isEmpty()) {
            return ResponseEntity.badRequest().body(
                    new ErrorResponse("Query text is required")
            );
        }

        try {
            // Execute without user or task tracking
            QueryExecutionService.QueryExecutionResult result =
                    queryExecutionService.executeQuery(null, null, request.getQuery());

            return ResponseEntity.ok(result);

        } catch (Exception e) {
            return ResponseEntity.internalServerError().body(
                    new ErrorResponse("Query execution failed: " + e.getMessage())
            );
        }
    }

    /**
     * Request DTO
     */
    @Data
    public static class QueryRequest {
        private String query;
        private Long taskId;
    }

    /**
     * Error response DTO
     */
    @Data
    public static class ErrorResponse {
        private final String error;
        private final long timestamp;

        public ErrorResponse(String error) {
            this.error = error;
            this.timestamp = System.currentTimeMillis();
        }
    }
}
