module PriceAndStockEditing
  PRICE_FORMAT = /\A(\d+(\.\d*)?|\.\d+)\z/
  STOCK_FORMAT = /\A\d+\z/

  private

  def update_price_and_stock(resource)
    input = params.expect(resource => %i[price stock stock_unlimited])
    error = invalid_input_message(input)
    return render(json: { error: error }, status: :unprocessable_content) if error

    render json: yield(price_and_stock_changes(input))
  rescue Jumpseller::ApiClient::BadRequest, Jumpseller::ApiClient::UnprocessableEntity => e
    render json: { error: rejection_message(e) }, status: :unprocessable_content
  rescue Jumpseller::ApiClient::NotFound => e
    raise unless jumpseller_message(e).to_s.start_with?("Could not save")

    render json: { error: rejection_message(e) }, status: :unprocessable_content
  end

  def invalid_input_message(input)
    if input.key?(:price) && !input[:price].to_s.match?(PRICE_FORMAT)
      "Price must be a number of 0 or more."
    elsif input.key?(:stock) && !input[:stock].to_s.match?(STOCK_FORMAT)
      "Stock must be a whole number of 0 or more."
    end
  end

  def price_and_stock_changes(input)
    {
      price: (input[:price].to_s.to_f if input.key?(:price)),
      stock: (input[:stock].to_s.to_i if input.key?(:stock)),
      stock_unlimited: (ActiveModel::Type::Boolean.new.cast(input[:stock_unlimited]) if input.key?(:stock_unlimited))
    }.compact
  end

  def rejection_message(error)
    CGI.unescapeHTML(jumpseller_message(error).presence || "Jumpseller didn't accept these values.")
  end

  def jumpseller_message(error)
    error.body["message"] if error.body.is_a?(Hash)
  end
end
