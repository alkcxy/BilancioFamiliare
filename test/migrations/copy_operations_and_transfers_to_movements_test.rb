require "test_helper"
require Rails.root.join("db/migrate/20261223063942_copy_operations_and_transfers_to_movements").to_s

# Verifies the copy SQL of the migration that fills movements from the legacy
# tables. The legacy models are gone, so the source rows are inserted with raw
# SQL, exactly like the historical data the migration finds on a real database.
# The migration is executed directly (its up), not through LegacyMovementCopy:
# migrations must be self-contained.
class CopyOperationsAndTransfersToMovementsTest < ActiveSupport::TestCase
  setup do
    Movement.delete_all
    RecurrenceRule.delete_all
    @user = users(:one)
    @type = types(:one)
    @account = accounts(:one)
    @other = accounts(:two)
    @connection = ActiveRecord::Base.connection
    @connection.execute("DELETE FROM operation_withdrawals") if @connection.table_exists?(:operation_withdrawals)
    @connection.execute("DELETE FROM operations")
    @connection.execute("DELETE FROM transfers")
  end

  def run_copy
    ActiveRecord::Migration.suppress_messages do
      CopyOperationsAndTransfersToMovements.new.migrate(:up)
    end
  end

  def insert_operation(**attrs)
    a = {
      amount: 10, date: "2026-03-15", sign: "-", user_id: @user.id,
      type_id: @type.id, account_id: @account.id, note: "spesa"
    }.merge(attrs)
    @connection.execute(<<~SQL)
      INSERT INTO operations (amount, date, sign, user_id, type_id, account_id, note, raw_note, source_operation_id, year, month, day, created_at, updated_at)
      VALUES (#{a[:amount]}, '#{a[:date]}', '#{a[:sign]}', #{a[:user_id]}, #{a[:type_id]},
              #{a[:account_id].nil? ? 'NULL' : a[:account_id]}, '#{a[:note]}',
              #{a[:raw_note].nil? ? 'NULL' : "'#{a[:raw_note]}'"},
              #{a[:source_operation_id].nil? ? 'NULL' : a[:source_operation_id]},
              #{a[:date].to_date.year}, #{a[:date].to_date.month}, #{a[:date].to_date.day}, NOW(), NOW())
    SQL
    @connection.select_value("SELECT LAST_INSERT_ID()").to_i
  end

  def insert_transfer(**attrs)
    a = { amount: 50, date: "2026-03-20", user_id: @user.id, note: "giroconto",
          from_account_id: @account.id, to_account_id: @other.id }.merge(attrs)
    @connection.execute(<<~SQL)
      INSERT INTO transfers (amount, date, user_id, note, from_account_id, to_account_id, year, month, day, created_at, updated_at)
      VALUES (#{a[:amount]}, '#{a[:date]}', #{a[:user_id]}, '#{a[:note]}',
              #{a[:from_account_id].nil? ? 'NULL' : a[:from_account_id]},
              #{a[:to_account_id].nil? ? 'NULL' : a[:to_account_id]},
              #{a[:date].to_date.year}, #{a[:date].to_date.month}, #{a[:date].to_date.day}, NOW(), NOW())
    SQL
    @connection.select_value("SELECT LAST_INSERT_ID()").to_i
  end

  test "copy operations preserves ids and maps the sign to the null side" do
    out = insert_operation(sign: "-", account_id: @account.id)
    inn = insert_operation(sign: "+", account_id: @other.id, amount: 20)
    orphan = insert_operation(amount: 5, date: "2026-03-16", sign: "-", account_id: nil)

    run_copy

    m_out = Movement.find(out)
    assert_equal @account.id, m_out.from_account_id
    assert_nil m_out.to_account_id
    assert_equal @type.id, m_out.type_id
    assert_equal "spesa", m_out.note

    m_in = Movement.find(inn)
    assert_nil m_in.from_account_id
    assert_equal @other.id, m_in.to_account_id

    m_orphan = Movement.find(orphan)
    assert_nil m_orphan.from_account_id
    assert_nil m_orphan.to_account_id
    assert_equal @type.id, m_orphan.type_id
    assert_equal "-", m_orphan[:sign]

    assert_nil m_out[:sign]
    assert_nil m_in[:sign]
  end

  test "copy operations preserves the sign of orphan operations only" do
    orphan = insert_operation(amount: 5, date: "2026-03-16", sign: "+", account_id: nil)
    with_account = insert_operation(sign: "-", account_id: @account.id)

    run_copy

    assert_equal "+", Movement.find(orphan)[:sign]
    assert_nil Movement.find(with_account)[:sign]
  end

  test "copy operations preserves raw note, source and normalized dates" do
    master = insert_operation
    child = insert_operation(source_operation_id: master, date: "2026-04-15", raw_note: "ESSELUNGA")

    run_copy

    m = Movement.find(child)
    assert_equal master, m.source_movement_id
    assert_equal "ESSELUNGA", m.raw_note
    assert_equal [2026, 4, 15], [m.year, m.month, m.day]
  end

  test "copy transfers shifts ids by the max operation id and clears the category" do
    op = insert_operation
    t = insert_transfer

    run_copy

    m = Movement.find(t + op)
    assert_equal @account.id, m.from_account_id
    assert_equal @other.id, m.to_account_id
    assert_nil m.type_id
    assert_equal "giroconto", m.note
    assert_equal 50.0, m.amount.to_f
    assert_equal [2026, 3, 20], [m.year, m.month, m.day]
  end

  test "after the copy new movements get ids above the copied ones" do
    insert_operation
    run_copy
    max_copied = Movement.maximum(:id)

    m = Movement.create!(amount: 1, date: Date.new(2026, 5, 1), user: @user,
                         from_account: @account, to_account: @other)
    assert m.id > max_copied
  end
end
