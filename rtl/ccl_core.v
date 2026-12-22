`timescale 1ns / 1ps

module ccl_core #(
    parameter IMAGE_WIDTH  = 128,
    parameter IMAGE_HEIGHT = 128,
    parameter LABEL_WIDTH  = 16
) (
    input wire clk,
    input wire rst_n,

    // Interfaccia Slave AXI4-Stream (Pixel in Ingresso)
    input wire        s_axis_tdata,  // Ingresso pixel binario a 1 bit
    input wire        s_axis_tvalid, // Dati in ingresso validi
    output wire       s_axis_tready, // Pronto ad accettare dati in ingresso
    input wire        s_axis_tlast,  // Fine della riga
    input wire        s_axis_tuser,  // Inizio del frame (SOF)

    // Interfaccia Master AXI4-Stream (Etichette dei Pixel in Uscita)
    output reg [LABEL_WIDTH-1:0] m_axis_tdata,  // Etichetta del pixel
    output reg                   m_axis_tvalid, // Uscita valida
    input wire                    m_axis_tready, // Master pronto
    output reg                   m_axis_tlast,  // Fine della riga
    output reg                   m_axis_tuser   // Inizio del frame
);

    // Contatori di Coordinate
    reg [7:0] x_cnt;
    reg [7:0] y_cnt;

    // Registri del Pipeline Stage 1 (Registrazione dei Pixel in Ingresso)
    reg        px_reg;
    reg [7:0]  x_reg;
    reg [7:0]  y_reg;
    reg        sof_reg;
    reg        valid_reg;
    reg        tlast_reg;
    reg        tuser_reg;

    // Registri della Finestra di Vicinato (connettività a 8)
    reg [LABEL_WIDTH-1:0] label_A; // Ovest
    reg [LABEL_WIDTH-1:0] label_B; // Nord-Ovest
    reg [LABEL_WIDTH-1:0] label_C; // Nord
    reg [LABEL_WIDTH-1:0] label_D; // Nord-Est

    // Registro a Scorrimento del Buffer di Linea (Larghezza: LABEL_WIDTH, Profondità: IMAGE_WIDTH - 2)
    reg [LABEL_WIDTH-1:0] line_buf [0:IMAGE_WIDTH-3];
    wire [LABEL_WIDTH-1:0] line_buf_out = line_buf[IMAGE_WIDTH-3];

    // Contatore delle Etichette
    reg [LABEL_WIDTH-1:0] label_cnt;

    // Segnale Ready dello Slave AXI
    assign s_axis_tready = rst_n && m_axis_tready;

    // Logica del Contatore di Coordinate
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x_cnt <= 0;
            y_cnt <= 0;
        end else if (s_axis_tvalid && s_axis_tready) begin
            if (s_axis_tuser) begin
                x_cnt <= 1;
                y_cnt <= 0;
            end else if (x_cnt == IMAGE_WIDTH - 1) begin
                x_cnt <= 0;
                y_cnt <= (y_cnt == IMAGE_HEIGHT - 1) ? 0 : y_cnt + 1;
            end else begin
                x_cnt <= x_cnt + 1;
            end
        end
    end

    // Stage 1: Registrazione degli Ingressi nel Pipeline
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            px_reg    <= 0;
            x_reg     <= 0;
            y_reg     <= 0;
            sof_reg   <= 0;
            valid_reg <= 0;
            tlast_reg <= 0;
            tuser_reg <= 0;
        end else if (m_axis_tready) begin
            valid_reg <= s_axis_tvalid;
            if (s_axis_tvalid) begin
                px_reg    <= s_axis_tdata;
                x_reg     <= x_cnt;
                y_reg     <= y_cnt;
                sof_reg   <= s_axis_tuser;
                tlast_reg <= s_axis_tlast;
                tuser_reg <= s_axis_tuser;
            end
        end
    end

    // Stage 2: Finestra di Vicinato e Assegnazione delle Etichette
    wire valid_A = (x_reg > 0) && (label_A != 0);
    wire valid_B = (x_reg > 0) && (y_reg > 0) && (label_B != 0);
    wire valid_C = (y_reg > 0) && (label_C != 0);
    wire valid_D = (x_reg < IMAGE_WIDTH-1) && (y_reg > 0) && (label_D != 0);

    reg [LABEL_WIDTH-1:0] min_label;
    always @(*) begin
        min_label = 0;
        if (valid_A) min_label = label_A;
        if (valid_B && (min_label == 0 || label_B < min_label)) min_label = label_B;
        if (valid_C && (min_label == 0 || label_C < min_label)) min_label = label_C;
        if (valid_D && (min_label == 0 || label_D < min_label)) min_label = label_D;
    end

    wire [LABEL_WIDTH-1:0] current_label_cnt = (sof_reg) ? 0 : label_cnt;
    wire [LABEL_WIDTH-1:0] assigned_label = (px_reg) ? ((min_label == 0) ? (current_label_cnt + 1) : min_label) : 0;

    // Aggiornamento del Contatore delle Etichette
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            label_cnt <= 0;
        end else if (valid_reg && m_axis_tready) begin
            if (sof_reg) begin
                if (px_reg) begin
                    label_cnt <= 1;
                end else begin
                    label_cnt <= 0;
                end
            end else if (px_reg && (min_label == 0)) begin
                label_cnt <= label_cnt + 1;
            end
        end
    end

    // Logica del Registro a Scorrimento del Buffer di Linea
    integer k;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (k = 0; k < IMAGE_WIDTH-2; k = k + 1) begin
                line_buf[k] <= 0;
            end
        end else if (valid_reg && m_axis_tready) begin
            line_buf[0] <= assigned_label;
            for (k = 1; k < IMAGE_WIDTH-2; k = k + 1) begin
                line_buf[k] <= line_buf[k-1];
            end
        end
    end

    // Logica del Registro a Scorrimento della Finestra di Vicinato
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            label_A <= 0;
            label_B <= 0;
            label_C <= 0;
            label_D <= 0;
        end else if (valid_reg && m_axis_tready) begin
            if (sof_reg) begin
                label_A <= assigned_label;
                label_D <= line_buf_out;
                label_C <= 0;
                label_B <= 0;
            end else begin
                label_A <= assigned_label;
                label_D <= line_buf_out;
                label_C <= label_D;
                label_B <= label_C;
            end
        end
    end

    // Stage 3: Uscite dell'Interfaccia Master (registrate con ritardo di 1 ciclo)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_axis_tdata  <= 0;
            m_axis_tvalid <= 0;
            m_axis_tlast  <= 0;
            m_axis_tuser  <= 0;
        end else if (m_axis_tready) begin
            m_axis_tvalid <= valid_reg;
            m_axis_tdata  <= assigned_label;
            m_axis_tlast  <= tlast_reg;
            m_axis_tuser  <= tuser_reg;
        end
    end

endmodule
