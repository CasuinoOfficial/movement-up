module up::up {
    use std::signer;
    use std::string;
    use std::string::String;
    use std::vector;
    use std::acl::{Self, ACL};
    use aptos_std::type_info;
    use aptos_framework::code;
    use aptos_framework::account::{Self, SignerCapability};
    use aptos_framework::aptos_account;
    use aptos_framework::coin;
    use aptos_framework::coin::{MintCapability, BurnCapability, FreezeCapability};
    use aptos_framework::resource_account;

    /// The coin is already registered under UP.
    const ERR_COIN_REGISTERED: u64 = 0;

    /// The coin is not yet registered under UP.
    const ERR_COIN_NOT_REGISTERED: u64 = 1;

    struct UP has key {
        signer_cap: SignerCapability,
        registered_coins: vector<String>,
        acl: ACL
    }

    struct Capabilities<phantom CoinType> has key {
        mint_cap: MintCapability<CoinType>,
        burn_cap: BurnCapability<CoinType>,
        freeze_cap: FreezeCapability<CoinType>
    }

    fun init_module(resource: &signer) {

        let acl = acl::empty();

        acl::add(&mut acl, @deployer);

        move_to(
            resource,
            UP {
                signer_cap: resource_account::retrieve_resource_account_cap(
                    resource, @deployer
                ),
                registered_coins: vector::empty(),
                acl
            }
        );
    }

    public entry fun init_coin<CoinType>(
        signer: &signer,
        name: vector<u8>,
        symbol: vector<u8>,
        decimals: u8,
        monitor_supply: bool
    ) acquires UP {
        assert!(!is_registered<CoinType>(), ERR_COIN_REGISTERED);

        let up = acl_guarded_borrow_mut_up(signer);

        let (burn_cap, freeze_cap, mint_cap) =
            coin::initialize<CoinType>(
                signer,
                string::utf8(name),
                string::utf8(symbol),
                decimals,
                monitor_supply
            );

        let resource_signer = &get_resource_signer(up);

        move_to(
            resource_signer,
            Capabilities<CoinType> { mint_cap, burn_cap, freeze_cap }
        );

        vector::push_back(&mut up.registered_coins, type_info::type_name<CoinType>());

        coin::register<CoinType>(resource_signer);
    }

    public entry fun mint_to<CoinType>(
        signer: &signer, to: address, amount: u64
    ) acquires Capabilities, UP {
        assert!(is_registered<CoinType>(), ERR_COIN_REGISTERED);

        acl_guarded_borrow_mut_up(signer);

        aptos_account::deposit_coins<CoinType>(
            to,
            coin::mint(amount, &borrow_capabilities<CoinType>().mint_cap)
        );
    }

    public entry fun add_admin(signer: &signer, admin: address) acquires UP {
        let up = acl_guarded_borrow_mut_up(signer);

        acl::add(&mut up.acl, admin);
    }

    public entry fun remove_admin(signer: &signer, admin: address) acquires UP {
        let up = acl_guarded_borrow_mut_up(signer);

        acl::remove(&mut up.acl, admin);
    }

    public entry fun upgrade_package(
        signer: &signer, metadata_serialized: vector<u8>, code: vector<vector<u8>>
    ) acquires UP {
        let up = acl_guarded_borrow_mut_up(signer);

        let up_signer = &get_resource_signer(up);

        code::publish_package_txn(up_signer, metadata_serialized, code);
    }

    #[view]
    public fun registered_coins(): vector<String> acquires UP {
        let up = borrow_global<UP>(get_resource_address());
        up.registered_coins
    }

    #[view]
    public fun is_registered<CoinType>(): bool {
        exists<Capabilities<CoinType>>(get_resource_address())
    }

    inline fun acl_guarded_borrow_mut_up(signer: &signer): &mut UP acquires UP {
        let up = borrow_global_mut<UP>(get_resource_address());

        acl::assert_contains(&up.acl, signer::address_of(signer));

        up
    }

    inline fun borrow_capabilities<CoinType>(): &Capabilities<CoinType> {
        borrow_global<Capabilities<CoinType>>(get_resource_address())
    }

    inline fun get_resource_signer(up: &UP): signer {
        account::create_signer_with_capability(&up.signer_cap)
    }

    inline fun get_resource_address(): address {
        @up
    }
}
