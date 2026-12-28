//============================================================================
//
//   OpenEmu frontend for Stella
//
//   This program is free software; you can redistribute it and/or modify it
//   under the terms of the GNU General Public License as published by the
//   Free Software Foundation; either version 2 of the License, or (at your
//   option) any later version.
//============================================================================

#ifndef OSYSTEM_OPENEMU_HXX
#define OSYSTEM_OPENEMU_HXX

#include <cstdlib>
#include <string>
#include <unistd.h>

#include "FSNode.hxx"
#include "OSystem.hxx"
#include "repository/CompositeKeyValueRepositoryNoop.hxx"
#include "repository/KeyValueRepositoryNoop.hxx"

/**
  Minimal OSystem implementation for the OpenEmu core plugin.

  OpenEmu owns the game library, configuration and save states, so Stella's
  settings and property persistence are stubbed out.  Stella still needs a
  writable directory for its state/NVRAM paths and transient files; use a
  per-process directory under the system temporary directory instead of
  touching the user's home directory.
*/
class OSystemOpenEmu : public OSystem
{
  public:
    OSystemOpenEmu() = default;
    ~OSystemOpenEmu() override = default;

    void getBaseDirectories(string& basedir, string& homedir,
                            bool /*useappdir*/, string_view /*usedir*/) override
    {
      const char* tmp = std::getenv("TMPDIR");
      string base = (tmp != nullptr && tmp[0] != '\0') ? tmp : "/tmp/";
      if(base.back() != '/')
        base += '/';
      base += "OpenEmu-Stella-";
      base += std::to_string(getpid());
      basedir = base;
      homedir = base;
    }

    shared_ptr<KeyValueRepository> getSettingsRepository() override
    {
      return make_shared<KeyValueRepositoryNoop>();
    }

    shared_ptr<CompositeKeyValueRepository> getPropertyRepository() override
    {
      return make_shared<CompositeKeyValueRepositoryNoop>();
    }

    shared_ptr<CompositeKeyValueRepositoryAtomic> getHighscoreRepository() override
    {
      return make_shared<CompositeKeyValueRepositoryNoop>();
    }

  protected:
    void initPersistence(FSNode& /*basedir*/) override { }
    string describePresistence() override { return "none"; }

  private:
    OSystemOpenEmu(const OSystemOpenEmu&) = delete;
    OSystemOpenEmu(OSystemOpenEmu&&) = delete;
    OSystemOpenEmu& operator=(const OSystemOpenEmu&) = delete;
    OSystemOpenEmu& operator=(OSystemOpenEmu&&) = delete;
};

#endif
