import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:hive_ce/hive.dart';

class LoginAccountAdapter extends TypeAdapter<LoginAccount> {
  @override
  final int typeId = 9;

  @override
  LoginAccount read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LoginAccount(
      fields[0] as DefaultCookieJar,
      fields[1] as String?,
      fields[2] as String?,
      (fields[3] as List?)?.cast<AccountType>().toSet(),
      fields[4] as String?,
      fields[5] as String?,
      fields[6] as String?,
      fields[7] as String?,
      fields[8] as String?,
      fields[9] as String?,
      fields[10] as String?,
      (fields[11] as num?)?.toInt(),
      fields[12] as String?,
      fields[13] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, LoginAccount obj) {
    writer
      ..writeByte(14)
      ..writeByte(0)
      ..write(obj.cookieJar)
      ..writeByte(1)
      ..write(obj.accessKey)
      ..writeByte(2)
      ..write(obj.refresh)
      ..writeByte(3)
      ..write(obj.type.toList())
      ..writeByte(4)
      ..write(obj.buvid)
      ..writeByte(5)
      ..write(obj.buvidRemote)
      ..writeByte(6)
      ..write(obj.deviceModel)
      ..writeByte(7)
      ..write(obj.radioVersion)
      ..writeByte(8)
      ..write(obj.fpLocal)
      ..writeByte(9)
      ..write(obj.appBuild)
      ..writeByte(10)
      ..write(obj.appChannel)
      ..writeByte(11)
      ..write(obj.buvidMode)
      ..writeByte(12)
      ..write(obj.osVer)
      ..writeByte(13)
      ..write(obj.network);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoginAccountAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
