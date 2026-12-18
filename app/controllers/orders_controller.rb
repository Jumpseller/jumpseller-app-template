class OrdersController < ApplicationController
  PER_PAGE = 50
  STATUSES = %w[pending_payment paid canceled abandoned].freeze
  FIELDS = %w[id created_at status total currency customer].join(",")
  MIN_QUERY_LENGTH = 3

  def index
    page = current_page
    status = params[:status].presence_in(STATUSES)
    typed = typed_order_query
    query = typed if typed.to_s.length >= MIN_QUERY_LENGTH
    filters = { status_filters: status, fields: FIELDS, page: page, limit: PER_PAGE }.compact
    orders, has_next_page = query ? search_orders(filters.merge(query: query)) : list_orders(filters)

    render_page("Orders", {
      orders: orders.map { |order| order_props(order) },
      status: status,
      query: query,
      shortQuery: (typed || search_query unless query),
      adminUrl: admin_url,
      page: page,
      hasNextPage: has_next_page
    })
  rescue Jumpseller::ApiClient::QuotaExceeded
    raise unless query

    render_page("Orders", { orders: [], status: status, query: query, page: page, hasNextPage: false, searchLimited: true })
  end

  private

  def typed_order_query
    search_query&.delete_prefix("#")&.strip.presence
  end

  def list_orders(filters)
    orders = current_store.api.get("orders", filters).map { |item| item.fetch("order") }
    [ orders, orders.size == PER_PAGE ]
  end

  def search_orders(filters)
    result = current_store.api.get("orders/search", filters)
    [ result["orders"] || [], filters[:page] * PER_PAGE < result["count"].to_i ]
  end

  def order_props(order)
    {
      id: order["id"],
      createdAt: Time.zone.parse(order["created_at"].to_s)&.iso8601,
      customer: order.dig("customer", "fullname"),
      status: order["status"],
      total: order["total"],
      currency: order["currency"]
    }
  end
end
