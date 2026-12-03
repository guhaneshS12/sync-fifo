`timescale 1ns/1ps

module sync_fifo_tb1;

    localparam int DATA_WIDTH = 8;
    localparam int DEPTH      = 16;

    logic                  clk = 0;
    logic                  reset;
    logic                  wr_en, rd_en;
    logic [DATA_WIDTH-1:0] wdata;
    logic [DATA_WIDTH-1:0] rdata;
    logic                  empty, full;

    always #5 clk = ~clk;

    sync_fifo1 #(.DATA_WIDTH(DATA_WIDTH), .DEPTH(DEPTH)) dut (
        .clk(clk), .reset(reset),
        .wr_en(wr_en), .rd_en(rd_en), .wdata(wdata),
        .rdata(rdata), .empty(empty), .full(full)
    );

    // ------------------------------------------------------------
    // Scoreboard / reference model
    // Samples the pre-edge state at every posedge (inputs are driven
    // on negedge, so there are no races with the DUT).
    // ------------------------------------------------------------
    logic [DATA_WIDTH-1:0] q [$];          // reference FIFO
    logic                  exp_valid;      // a read was accepted last edge
    logic [DATA_WIDTH-1:0] exp_data;       // data expected on rdata now
    bit                    seen_reset;

    int errors = 0;
    int checks = 0;

    // coverage counters
    int cov_full, cov_empty, cov_wr_only, cov_rd_only;
    int cov_simul_full, cov_simul_empty, cov_simul_mid, cov_wr_on_full, cov_rd_on_empty;

    always @(posedge clk) begin
        bit do_rd_m, do_wr_m;

        if (reset) begin
            q.delete();
            exp_valid  = 0;
            seen_reset = 1;
        end
        else if (seen_reset) begin
            // 1. check data from the read accepted on the previous edge
            if (exp_valid) begin
                checks++;
                if (rdata !== exp_data) begin
                    errors++;
                    $display("[%0t] ERROR rdata: got %0h expected %0h", $time, rdata, exp_data);
                end
            end

            // 2. check flags (pre-edge state)
            checks += 2;
            if (empty !== (q.size() == 0)) begin
                errors++;
                $display("[%0t] ERROR empty: got %b, model size %0d", $time, empty, q.size());
            end
            if (full !== (q.size() == DEPTH)) begin
                errors++;
                $display("[%0t] ERROR full: got %b, model size %0d", $time, full, q.size());
            end

            // 3. coverage
            if (q.size() == DEPTH) begin
                cov_full++;
                if (wr_en && !rd_en) cov_wr_on_full++;
                if (wr_en &&  rd_en) cov_simul_full++;
            end
            if (q.size() == 0) begin
                cov_empty++;
                if (rd_en && !wr_en) cov_rd_on_empty++;
                if (wr_en &&  rd_en) cov_simul_empty++;
            end
            if (q.size() > 0 && q.size() < DEPTH && wr_en && rd_en) cov_simul_mid++;

            // 4. update model (same rules as the DUT spec)
            do_rd_m = rd_en && (q.size() > 0);
            do_wr_m = wr_en && ((q.size() < DEPTH) || do_rd_m);

            exp_valid = do_rd_m;
            if (do_rd_m) exp_data = q.pop_front();   // read sees OLD contents
            if (do_wr_m) q.push_back(wdata);
        end
    end

    // ------------------------------------------------------------
    // Driver helpers (drive on negedge)
    // ------------------------------------------------------------
    task automatic drive(input bit w, input bit r, input logic [DATA_WIDTH-1:0] d);
        @(negedge clk);
        wr_en = w;
        rd_en = r;
        wdata = d;
    endtask

    task automatic idle();
        drive(0, 0, $urandom);
    endtask

    // Directed check of flags (call right after drive/idle, at a negedge)
    task automatic check_flags(input bit exp_empty, input bit exp_full, input string tag);
        checks += 2;
        if (empty !== exp_empty) begin
            errors++;
            $display("[%0t] ERROR (%s) empty=%b expected %b", $time, tag, empty, exp_empty);
        end
        if (full !== exp_full) begin
            errors++;
            $display("[%0t] ERROR (%s) full=%b expected %b", $time, tag, full, exp_full);
        end
    endtask

    task automatic do_reset(input int cycles);
        @(negedge clk);
        reset = 1;
        repeat (cycles) begin
            wr_en = $urandom; rd_en = $urandom; wdata = $urandom;  // inputs must be ignored
            @(negedge clk);
        end
        reset = 0;
        wr_en = 0; rd_en = 0;
    endtask

    task automatic random_phase(input int cycles, input int wr_pct, input int rd_pct);
        repeat (cycles)
            drive(($urandom_range(99) < wr_pct),
                  ($urandom_range(99) < rd_pct),
                  $urandom);
    endtask

    // ------------------------------------------------------------
    // Test sequence
    // ------------------------------------------------------------
    initial begin
        $dumpfile("sync_fifo_tb1.vcd");
        $dumpvars(0, sync_fifo_tb1);

        reset = 1; wr_en = 0; rd_en = 0; wdata = 0;
        repeat (3) @(negedge clk);
        reset = 0;

        // ---- Test 1: state after reset
        check_flags(1, 0, "after reset");

        // ---- Test 2: fill completely, then try to overflow
        repeat (DEPTH) drive(1, 0, $urandom);
        idle();
        check_flags(0, 1, "after fill");
        repeat (4) drive(1, 0, $urandom);      // overflow attempts, must be ignored
        idle();
        check_flags(0, 1, "after overflow attempts");

        // ---- Test 3: simultaneous read/write while full (occupancy must stay full)
        repeat (2 * DEPTH) drive(1, 1, $urandom);
        idle();
        check_flags(0, 1, "simul at full");

        // ---- Test 4: drain completely, then try to underflow
        repeat (DEPTH + 4) drive(0, 1, $urandom);
        idle(); idle();
        check_flags(1, 0, "after drain");

        // ---- Test 5: simultaneous read/write starting from empty
        repeat (6) drive(1, 1, $urandom);
        idle(); idle();

        // ---- Test 6: pointer wrap-around at half-full (many laps)
        repeat (DEPTH) drive(0, 1, $urandom);          // clear out
        repeat (DEPTH / 2) drive(1, 0, $urandom);      // half-fill
        repeat (6 * DEPTH) drive(1, 1, $urandom);      // keep level, wrap pointers
        repeat (DEPTH) drive(0, 1, $urandom);          // drain
        idle(); idle();

        // ---- Test 7: single write then single read
        drive(1, 0, 8'hA5);
        drive(0, 1, $urandom);
        idle(); idle();
        check_flags(1, 0, "single write/read");

        // ---- Test 8: random stress with different traffic mixes
        random_phase(5000, 50, 50);
        random_phase(3000, 90, 10);   // mostly full
        random_phase(3000, 10, 90);   // mostly empty
        random_phase(3000, 100, 100); // always both
        random_phase(3000, 70, 70);

        // ---- Test 9: reset in the middle of operation
        random_phase(100, 80, 20);
        do_reset(2);
        idle();
        check_flags(1, 0, "after mid-run reset");
        random_phase(5000, 60, 60);

        // ---- Final drain and report
        repeat (DEPTH + 2) drive(0, 1, $urandom);
        idle(); idle(); idle();
        check_flags(1, 0, "final");

        $display("------------------------------------------------");
        $display("Checks run          : %0d", checks);
        $display("Cycles at full      : %0d", cov_full);
        $display("Cycles at empty     : %0d", cov_empty);
        $display("Write on full       : %0d", cov_wr_on_full);
        $display("Read on empty       : %0d", cov_rd_on_empty);
        $display("Simul rd/wr @ full  : %0d", cov_simul_full);
        $display("Simul rd/wr @ empty : %0d", cov_simul_empty);
        $display("Simul rd/wr @ mid   : %0d", cov_simul_mid);
        $display("------------------------------------------------");

        if (cov_full == 0 || cov_empty == 0 || cov_simul_full == 0 ||
            cov_simul_empty == 0 || cov_simul_mid == 0)
            $display("WARNING: some corner cases were never exercised");

        if (errors == 0) $display("TEST PASSED");
        else             $display("TEST FAILED with %0d errors", errors);

        $finish;
    end

endmodule