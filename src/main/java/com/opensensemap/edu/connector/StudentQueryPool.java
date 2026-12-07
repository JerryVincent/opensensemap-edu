package com.opensensemap.edu.connector;

import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;
import jakarta.annotation.PreDestroy;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;

/**
 * Connection pool for student SQL, logged in as the restricted database user.
 */
@Component
public class StudentQueryPool {

    private final HikariDataSource dataSource;

    public StudentQueryPool(
            @Value("${spring.datasource.url}") String url,
            @Value("${edu.query.datasource.username}") String username,
            @Value("${edu.query.datasource.password}") String password) {
        if (password.isBlank()) {
            throw new IllegalStateException("EDU_QUERY_PASSWORD is not set. Run "
                    + "sql/secure_student_queries.sql and configure the same password (see README).");
        }

        // Deliberately not a Spring bean, so JPA keeps using the main data source.
        HikariConfig config = new HikariConfig();
        config.setPoolName("student-queries");
        config.setJdbcUrl(url);
        config.setUsername(username);
        config.setPassword(password);
        config.setMaximumPoolSize(5);
        config.setMinimumIdle(1);
        config.setReadOnly(true);
        // Read-only mode is only enforced inside a transaction
        config.setAutoCommit(false);
        this.dataSource = new HikariDataSource(config);

        try {
            verifyRestrictedLogin();
        } catch (RuntimeException e) {
            dataSource.close();
            throw e;
        }
    }

    /** Refuse to start if student queries could read account data. */
    private void verifyRestrictedLogin() {
        String sql = "SELECT rolsuper OR has_any_column_privilege(current_user, 'public.edu_user', 'SELECT') "
                + "FROM pg_roles WHERE rolname = current_user";
        try (Connection conn = dataSource.getConnection();
             Statement stmt = conn.createStatement();
             ResultSet rs = stmt.executeQuery(sql)) {
            if (!rs.next() || rs.getBoolean(1)) {
                throw new IllegalStateException("The student query login can read account data. "
                        + "Run sql/secure_student_queries.sql and check edu.query.datasource.* settings.");
            }
        } catch (SQLException e) {
            throw new IllegalStateException("Could not check the student query login", e);
        }
    }

    public Connection getConnection() throws SQLException {
        return dataSource.getConnection();
    }

    @PreDestroy
    public void close() {
        dataSource.close();
    }
}
