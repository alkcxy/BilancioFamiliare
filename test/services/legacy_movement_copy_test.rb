require "test_helper"

class LegacyMovementCopyTest < ActiveSupport::TestCase
  setup do
    Movement.delete_all
    RecurrenceRule.delete_all
    Operation.delete_all
    Transfer.delete_all
    @user = users(:one)
    @type = types(:one)
    @account = accounts(:one)
    @other = accounts(:two)
  end

  def create_operation(**attrs)
    Operation.create!({
      amount: 10, date: Date.new(2026, 3, 15), sign: "-", user: @user,
      type: @type, account: @account, note: "spesa"
    }.merge(attrs))
  end

  test "copy operations preserves ids and maps the sign to the null side" do
    out = create_operation(sign: "-", account: @account)
    inn = create_operation(sign: "+", account: @other, amount: 20)
    orphan = Operation.new(amount: 5, date: Date.new(2026, 3, 16), sign: "-", user: @user, type: @type, account: nil)
    orphan.save!(validate: false)

    LegacyMovementCopy.copy_operations

    m_out = Movement.find(out.id)
    assert_equal @account.id, m_out.from_account_id
    assert_nil m_out.to_account_id
    assert_equal @type.id, m_out.type_id
    assert_equal "spesa", m_out.note

    m_in = Movement.find(inn.id)
    assert_nil m_in.from_account_id
    assert_equal @other.id, m_in.to_account_id

    m_orphan = Movement.find(orphan.id)
    assert_nil m_orphan.from_account_id
    assert_nil m_orphan.to_account_id
    assert_equal @type.id, m_orphan.type_id
    assert_equal "-", m_orphan[:sign]

    assert_nil m_out[:sign]
    assert_nil m_in[:sign]
  end

  test "copy operations preserves the sign of orphan operations only" do
    orphan = Operation.new(amount: 5, date: Date.new(2026, 3, 16), sign: "+", user: @user, type: @type, account: nil)
    orphan.save!(validate: false)
    with_account = create_operation(sign: "-", account: @account)

    LegacyMovementCopy.copy_operations

    assert_equal "+", Movement.find(orphan.id)[:sign]
    assert_nil Movement.find(with_account.id)[:sign]
  end

  test "copy operations preserves raw note, source and normalized dates" do
    master = create_operation
    child = create_operation(source_operation_id: master.id, date: Date.new(2026, 4, 15), raw_note: "ESSELUNGA")

    LegacyMovementCopy.copy_operations

    m = Movement.find(child.id)
    assert_equal master.id, m.source_movement_id
    assert_equal "ESSELUNGA", m.raw_note
    assert_equal [2026, 4, 15], [m.year, m.month, m.day]
    assert_equal child.created_at.to_i, m.created_at.to_i
  end

  test "copy transfers shifts ids by the max operation id and clears the category" do
    op = create_operation
    t = Transfer.create!(from_account: @account, to_account: @other, amount: 50,
                         date: Date.new(2026, 3, 20), user: @user, note: "giroconto")

    LegacyMovementCopy.copy_all

    m = Movement.find(t.id + op.id)
    assert_equal @account.id, m.from_account_id
    assert_equal @other.id, m.to_account_id
    assert_nil m.type_id
    assert_equal "giroconto", m.note
    assert_equal 50.0, m.amount.to_f
    assert_equal [2026, 3, 20], [m.year, m.month, m.day]
  end

  test "after the copy new movements get ids above the copied ones" do
    create_operation
    LegacyMovementCopy.copy_all
    max_copied = Movement.maximum(:id)

    m = Movement.create!(amount: 1, date: Date.new(2026, 5, 1), user: @user,
                         from_account: @account, to_account: @other)
    assert m.id > max_copied
  end
end
