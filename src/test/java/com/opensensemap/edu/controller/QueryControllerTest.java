package com.opensensemap.edu.controller;

import com.opensensemap.edu.model.entity.EduUser;
import com.opensensemap.edu.repository.EduUserRepository;
import com.opensensemap.edu.service.QueryExecutionService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.List;
import java.util.Optional;

import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Progress must belong to the logged-in user, whatever user id the request claims. */
class QueryControllerTest {

    private final QueryExecutionService service = mock(QueryExecutionService.class);
    private final EduUserRepository users = mock(EduUserRepository.class);
    private MockMvc mvc;

    @BeforeEach
    void setUp() {
        EduUser alice = new EduUser();
        alice.setId(1L);
        when(users.findByUsername("alice")).thenReturn(Optional.of(alice));
        when(users.findByUsername("anonymousUser")).thenReturn(Optional.empty());
        mvc = MockMvcBuilders.standaloneSetup(new QueryController(service, users)).build();
    }

    private MockHttpServletRequestBuilder requestClaimingUser2() {
        return post("/api/query/execute").contentType(MediaType.APPLICATION_JSON)
                .content("{\"query\":\"SELECT 1\",\"taskId\":7,\"userId\":2}");
    }

    @Test
    void usesLoggedInUserInsteadOfClaimedId() throws Exception {
        mvc.perform(requestClaimingUser2()
                        .principal(new UsernamePasswordAuthenticationToken("alice", null, List.of())))
                .andExpect(status().isOk());
        verify(service).executeQuery(1L, 7L, "SELECT 1");
    }

    @Test
    void anonymousVisitorCannotClaimAnId() throws Exception {
        mvc.perform(requestClaimingUser2()).andExpect(status().isOk());
        verify(service).executeQuery(null, 7L, "SELECT 1");
    }
}
