`timescale 1ns / 1ps

module ccl_tb;

    parameter IMAGE_WIDTH  = 128;
    parameter IMAGE_HEIGHT = 128;
    parameter LABEL_WIDTH  = 16;

    reg clk;
    reg rst_n;

    // Slave AXI-Stream (Ingresso)
    reg        s_axis_tdata;
    reg        s_axis_tvalid;
    wire       s_axis_tready;
    reg        s_axis_tlast;
    reg        s_axis_tuser;

    // Master AXI-Stream (Uscita)
    wire [LABEL_WIDTH-1:0] m_axis_tdata;
    wire                   m_axis_tvalid;
    wire                   m_axis_tready;
    wire                   m_axis_tlast;
    wire                   m_axis_tuser;

    // Istanziazione dell'UUT (Unit Under Test)
    ccl_core #(
        .IMAGE_WIDTH(IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT),
        .LABEL_WIDTH(LABEL_WIDTH)
    ) uut (
        .clk(clk),
        .rst_n(rst_n),
        .s_axis_tdata(s_axis_tdata),
        .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tready(s_axis_tready),
        .s_axis_tlast(s_axis_tlast),
        .s_axis_tuser(s_axis_tuser),
        .m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast),
        .m_axis_tuser(m_axis_tuser)
    );

    // Generazione del Clock (100 MHz)
    always #5 clk = ~clk;

    // Memoria dei Pixel
    reg pixel_mem [0:16383];
    integer pixel_idx;
    integer rx_pixel_cnt;

    integer out_file;

    // Carica i dati di ingresso e apri il file di output
    initial begin
        $display("Loading input.hex...");
        $readmemh("input.hex", pixel_mem);

        out_file = $fopen("output.txt", "w");
        if (out_file == 0) begin
            $display("Error: Could not open output.txt");
            $finish;
        end
    end

    // Sequenza di Reset
    initial begin
        clk   = 0;
        rst_n = 0;
        #50;
        rst_n = 1;
        $display("Reset released. Starting simulation...");
    end

    // Logica del Driver Slave
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pixel_idx     <= 0;
            s_axis_tdata  <= 0;
            s_axis_tvalid <= 0;
            s_axis_tuser  <= 0;
            s_axis_tlast  <= 0;
        end else begin
            if (pixel_idx < IMAGE_WIDTH * IMAGE_HEIGHT) begin
                s_axis_tvalid <= 1'b1;
                s_axis_tdata  <= pixel_mem[pixel_idx];
                s_axis_tuser  <= (pixel_idx == 0);
                s_axis_tlast  <= ((pixel_idx + 1) % IMAGE_WIDTH == 0);

                if (s_axis_tready && s_axis_tvalid) begin
                    pixel_idx <= pixel_idx + 1;
                end
            end else begin
                s_axis_tvalid <= 1'b0;
                s_axis_tdata  <= 1'b0;
                s_axis_tuser  <= 1'b0;
                s_axis_tlast  <= 1'b0;
            end
        end
    end

    // Logica del Ricevitore Master e Scrittura su File
    assign m_axis_tready = 1'b1; // Sempre pronto a ricevere l'uscita

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_pixel_cnt <= 0;
        end else if (m_axis_tvalid && m_axis_tready) begin
            if (rx_pixel_cnt < IMAGE_WIDTH * IMAGE_HEIGHT) begin
                $fwrite(out_file, "%d\n", m_axis_tdata);
                rx_pixel_cnt <= rx_pixel_cnt + 1;
                
                // Stampa diagnostica occasionalmente
                if ((rx_pixel_cnt + 1) % 4096 == 0) begin
                    $display("Processed %d pixels...", rx_pixel_cnt + 1);
                end
            end
        end
    end

    // Logica separata di terminazione della simulazione
    always @(posedge clk) begin
        if (rx_pixel_cnt == IMAGE_WIDTH * IMAGE_HEIGHT) begin
            $fclose(out_file);
            $display("Simulation complete! Output file saved.");
            $finish;
        end
    end

    // Watchdog per il timeout
    initial begin
        #1000000;
        $display("Error: Simulation timeout!");
        if (out_file != 0) $fclose(out_file);
        $finish;
    end

endmodule
